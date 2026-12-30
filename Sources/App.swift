import SwiftUI
import UserNotifications

@main
struct BibbiaApp: App {
    @State private var reader: Reader
    @State private var marks: Marks
    @State private var pen = Pen()
    @State private var profile: Profile
    @State private var cloud: Cloud
    @State private var notices: Notices
    @Environment(\.scenePhase) private var phase

    init() {
        let reader = Reader()
        reader.systemIsDark = UITraitCollection.current.userInterfaceStyle == .dark
        Look.now = reader.look
        _reader = State(initialValue: reader)
        let marks = Marks(), profile = Profile()
        // Of marks that could not be read, the pages are not to be thrown away.
        if marks.isLoaded, marks.wasFound { Sheets.sweep(keeping: marks.all) }
        let cloud = Cloud(marks: marks, profile: profile)
        _marks = State(initialValue: marks)
        _profile = State(initialValue: profile)
        _cloud = State(initialValue: cloud)
        let notices = Notices()
        _notices = State(initialValue: notices)
        // Before the app is up, or the notice that opened it goes unheard.
        UNUserNotificationCenter.current().delegate = notices
        // Here and not with the first page: iOS can open the app unseen, to hand it what another device did.
        cloud.start()
    }

    var body: some Scene {
        WindowGroup {
            ReadingView(reader: reader, marks: marks, pen: pen, profile: profile, notices: notices)
                .preferredColorScheme(reader.appearance == .system ? nil : reader.appearance == .dark ? .dark : .light)
                .onChange(of: phase, initial: true) {
                    if phase == .background {
                        cloud.leave()
                        // Not as soon as a mark is taken out: it can still be put back.
                        if marks.isLoaded {
                            let all = marks.all
                            Task { await Reminders.keep(all) }
                        }
                    }
                    guard phase == .active else { return }
                    marks.retry()
                    profile.retry()
                    cloud.fetch()
                }
                .onChange(of: marks.all) { cloud.push() }
                .environment(cloud)
        }
    }
}

/// The book, its buttons in the margin and the card a button opens.
private struct ReadingView: View {
    private enum Panel { case bookmark, version, style, index }

    let reader: Reader
    let marks: Marks
    let pen: Pen
    let profile: Profile
    let notices: Notices
    @State private var book = BookRef()
    @State private var study = Study()
    @State private var panel: Panel?
    /// Where the clock's column ends. It grows when a timer or another activity joins the clock.
    @State private var clockBottom: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            let safe = geometry.safeAreaInsets
            let size = CGSize(width: geometry.size.width + safe.leading + safe.trailing,
                              height: geometry.size.height + safe.top + safe.bottom)
            // The clock takes a side of the screen and leaves a wide margin there, or sits above the page.
            let column = BookView.isColumn(max(safe.leading, safe.trailing))
            // The open book has room for the buttons under the clock; elsewhere they take the bottom corner.
            let top = column && BookView.isSpread(size)
            let split = top && !buttonsFit(under: clockBottom, in: size.height)
            ZStack(alignment: top ? .topTrailing : .bottomTrailing) {
                // Beside the page when the screen is wide, under it when it is tall.
                let beside = size.width > size.height
                let half = BookView.half(of: size)
                Pages(reader: reader, marks: marks, pen: pen, study: study, ref: book, covered: panel != nil || !isReady) { study($0) }
                    .accessibilityHidden(panel != nil || !isReady)
                    .frame(width: study.isCut ? half.width : size.width, height: study.isCut ? half.height : size.height)
                    // The page changes at once, and the panel slides over what it leaves.
                    .animation(nil, value: study.isCut)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    // A view on its way out loses its place in the stack: the panel would leave behind the page, unseen.
                    .zIndex(-1)
                if study.isOpen {
                    let side = column ? max(safe.leading, safe.trailing, BookView.column) : 26
                    StudyView(reader: reader, study: study, margins: EdgeInsets(
                        top: beside ? max(safe.top, 24) : 4, leading: beside ? 34 : side, bottom: column ? 24 : max(safe.bottom, 12) + 64, trailing: side)) { withAnimation(sliding) { study.finish(reader) } }
                        .frame(width: half.width, height: half.height)
                        .overlay(alignment: beside ? .leading : .top) { crease(beside: beside) }
                        .frame(width: size.width, height: size.height, alignment: .bottomTrailing)
                        .accessibilityHidden(panel != nil)
                        .transition(reduceMotion ? .opacity : .move(edge: beside ? .trailing : .bottom))
                }
                if beside, let spot = study.spot { thread(from: spot, to: CGPoint(x: half.width + 24, y: study.title)) }
                Color(BookText.shade).opacity(panel == nil ? 0 : reader.paper.isDark ? 0.4 : 0.12)
                    .onTapGesture {
                        // The first tap only puts the keyboard away.
                        if isKeyboard(safe.bottom) {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        } else { show(nil) }
                    }
                    .allowsHitTesting(panel != nil)
                    .accessibilityHidden(true)
                bookmark(in: size, column: column, bottom: safe.bottom)
                card(in: size, column: column, top: top, bottom: safe.bottom)
                // With no column for them, the bar takes the place of the buttons.
                // They come once the book is open.
                if isReady, column || !pen.isOn {
                    buttons(column: column, split: split)
                        .padding(.top, split ? 12 : top ? max(clockBottom, 24) : 0)
                        .padding(.trailing, column ? 26 : 20)
                        .padding(.bottom, split ? 12 : max(isKeyboard(safe.bottom) ? 0 : safe.bottom, column ? 24 : 12))
                        .transition(.opacity)
                }
                if pen.isOn, panel == nil { penBar(in: size, column: column, bottom: safe.bottom) }
            }
            .frame(width: size.width, height: size.height)
            .animation(.easeOut(duration: 0.3), value: isReady)
            .ignoresSafeArea()
            .onGeometryChange(for: CGFloat.self) { page in
                clockEnd(page.reservedRegions(kind: .occlusion).map(\.frame), in: page.size)
            } action: { bottom in
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) { clockBottom = bottom }
            }
        }
        .background(Color(BookLayout.paper))
        .overlay { if !isReady { FirstRun(profile: profile, pen: pen, book: book) } }
        .modifier(Appointments(reader: reader, profile: profile, isOpen: isReady && panel == nil))
        .onChange(of: scheme, initial: true) { if reader.appearance == .system { reader.systemIsDark = scheme == .dark } }
        .onChange(of: reader.look) { Look.now = reader.look }
        .onChange(of: pen.isOn) {
            // What was drawn last time is no longer a slip to take back.
            marks.forgetPast()
            // The pen needs the whole page.
            if pen.isOn { withAnimation(sliding) { study.close() } }
        }
        .onChange(of: notices.mark, initial: true) {
            guard let mark = notices.mark else { return }
            notices.mark = nil
            // As it is now, if it was drawn on since.
            reader.open(marks.all.first { $0.id == mark.id } ?? mark)
            study(nil)
        }
        .onChange(of: reader.visible) { study.follow(reader) }
        .onChange(of: reader.place.book) { study.follow(reader) }
        .animation(motion, value: pen.isOn)
    }

    private var isReady: Bool { profile.person.isReady }

    private var motion: Animation { reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0) }

    /// Half of the screen goes a long way: a spring would leave with a jerk.
    private var sliding: Animation { reduceMotion ? motion : .easeInOut(duration: 0.5) }

    private func penBar(in size: CGSize, column: Bool, bottom: CGFloat) -> some View {
        // Under the right page when there are two: the hinge is no place for a button.
        let width = BookView.isSpread(size) ? size.width / 2 - 92 : size.width - (column ? 90 : 24)
        return PenBar(pen: pen, marks: marks, closes: !column)
            .frame(maxWidth: min(width, 480))
            .padding(.trailing, column ? BookView.column : 12)
            .padding(.bottom, max(bottom, 12) - (column ? 14 : 0))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .transition(growing(from: .bottomTrailing))
    }

    /// The study lies on a page of its own.
    private func crease(beside: Bool) -> some View {
        LinearGradient(colors: [Color(BookText.shade).opacity(0.16), .clear], startPoint: beside ? .leading : .top, endPoint: beside ? .trailing : .bottom)
            .frame(width: beside ? 18 : nil, height: beside ? nil : 8)
            .allowsHitTesting(false)
    }

    /// Joins the verse on the page to its name in the study.
    private func thread(from start: CGPoint, to end: CGPoint) -> some View {
        Canvas { context, _ in
            let accent = GraphicsContext.Shading.color(Color(BookText.accent))
            var line = Path()
            let bend = end.x - 24 - 11
            line.move(to: start)
            line.addArc(tangent1End: CGPoint(x: bend, y: start.y), tangent2End: CGPoint(x: bend, y: end.y), radius: min(8, abs(end.y - start.y) / 2))
            line.addArc(tangent1End: CGPoint(x: bend, y: end.y), tangent2End: end, radius: min(8, abs(end.y - start.y) / 2))
            line.addLine(to: end)
            context.stroke(line, with: accent, lineWidth: 1)
            for dot in [start, end] { context.fill(Path(ellipseIn: CGRect(x: dot.x - 3, y: dot.y - 3, width: 6, height: 6)), with: accent) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        // It waits for the panel to be in its place, and leaves before it.
        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.4)), removal: .opacity.animation(.easeOut(duration: 0.1))))
    }

    private func buttons(column: Bool, split: Bool) -> some View {
        let layout = column ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            button(.bookmark, "Segnalibro") {
                Image(systemName: marks.savedPages(reader).isEmpty ? "bookmark" : "bookmark.fill").font(.system(size: 17, weight: .semibold))
            }
            .accessibilityValue(marks.savedPages(reader).isEmpty ? "" : "Pagina salvata")
            textButton
            if split { Spacer(minLength: 0) }
            Button {
                show(nil)
                pen.isOn.toggle()
            } label: { Image(systemName: "pencil.tip").font(.system(size: 17, weight: .semibold)) }
                .buttonStyle(RoundButton(selected: pen.isOn))
                .accessibilityLabel("Penna")
                .accessibilityAddTraits(pen.isOn ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Image(systemName: "pencil.tip"); Text("Penna") }
            button(.index, "Indice") { Image(systemName: "list.bullet").font(.system(size: 17, weight: .semibold)) }
        }
    }

    /// On a verse held on the page, or away.
    private func study(_ stop: Stop?) {
        withAnimation(sliding) {
            panel = nil
            pen.isOn = false
            if let stop { study.open(stop) } else { study.close() }
        }
    }

    /// A tap for the version, changed while reading. How the page looks is chosen once, so it takes a hold.
    private var textButton: some View {
        let isOpen = panel == .version || panel == .style
        return Button { show(isOpen ? nil : .version) } label: { Text("Aa").font(.system(size: 17, weight: .semibold)) }
            .buttonStyle(RoundButton(selected: isOpen))
            .highPriorityGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in show(.style) })
            .sensoryFeedback(.impact, trigger: panel == .style) { $1 }
            .accessibilityLabel("Versione")
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            .accessibilityAction(named: "Aspetto della pagina") { show(.style) }
    }

    private func button(_ target: Panel, _ name: String, @ViewBuilder icon: () -> some View) -> some View {
        Button { show(panel == target ? nil : target) } label: { icon() }
            .buttonStyle(RoundButton(selected: panel == target))
            .accessibilityLabel(name)
            .accessibilityAddTraits(panel == target ? .isSelected : [])
            .accessibilityShowsLargeContentViewer { icon(); Text(name) }
    }

    /// A card tucked between the pages: it slides out of the spine, or of the edge of a page on its own.
    private func bookmark(in size: CGSize, column: Bool, bottom: CGFloat) -> some View {
        let spread = BookView.isSpread(size)
        let spine = spread ? size.width / 2 : 0
        let width = min(size.width - spine - (column ? 90 : 24), 440)
        return ZStack(alignment: .topLeading) {
            if panel == .bookmark {
                BookmarkPanel(reader: reader, marks: marks, width: width, spread: spread) { show(nil) }
                    .frame(width: width)
                    .modifier(Tucked())
                    .accessibilityAction(.escape) { show(nil) }
                    .padding(.top, column ? 24 : 84)
                    .padding(.bottom, isKeyboard(bottom) ? bottom + 12 : column ? 24 : max(bottom, 12) + 56)
                    // Room for the shadow, which slides away too.
                    .padding(.trailing, 44)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading))
            }
        }
        .frame(width: size.width - spine, height: size.height, alignment: .topLeading)
        .clipped()
    }

    /// The buttons stay behind a keyboard, the only thing this tall at the bottom.
    private func isKeyboard(_ bottom: CGFloat) -> Bool { bottom > 100 }

    @ViewBuilder private func card(in size: CGSize, column: Bool, top: Bool, bottom: CGFloat) -> some View {
        // Over the right page when there are two, clear of the buttons either way.
        let spread = BookView.isSpread(size)
        let width = min(spread ? size.width / 2 - 92 : size.width - (column ? 90 : 24), 440)
        Group {
            switch panel {
            case .index:
                IndexPanel(reader: reader, profile: profile, pen: pen) {
                    study.follow(reader, asked: true)
                    show(nil)
                }
                    .frame(width: width)
                    .modifier(Card())
                    .transition(growing(from: top ? UnitPoint(x: 1, y: 0.25) : .bottomTrailing))
            case .version, .style:
                TextPanel(reader: reader, styling: panel == .style)
                    .frame(width: min(width, 340))
                    .modifier(Card())
                    .transition(growing(from: top ? UnitPoint(x: 1, y: 0.1) : .bottomTrailing))
            case .bookmark, nil:
                EmptyView()
            }
        }
        .accessibilityAction(.escape) { show(nil) }
        .padding(.top, column ? 24 : 84)
        .padding(.bottom, isKeyboard(bottom) ? bottom + 12 : column ? 24 : max(bottom, 12) + 56)
        .padding(.trailing, column ? BookView.column : 12)
    }

    private func growing(from anchor: UnitPoint) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.9, anchor: anchor).combined(with: .opacity)
    }

    private func show(_ target: Panel?) {
        withAnimation(motion) { panel = target }
    }
}

/// Counts the time spent on the pages and the chapters read, says when an appointment is kept
/// and keeps the reminders in step.
private struct Appointments: ViewModifier {
    private struct Plan: Equatable {
        var goal: Goal
        var isOn: Bool
        var isKept: Bool
        var isActive: Bool
        var isLoaded: Bool
    }

    /// What there is to read on the open pages.
    private struct Sight: Equatable {
        var verses: ClosedRange<Int>?
        var book: String
        var version: Version
        var isActive: Bool
    }

    private struct Progress: Equatable {
        var day: Int
        var isReady: Bool
        var isKept: Bool
        var best: Int
    }

    let reader: Reader
    let profile: Profile
    /// The pages are in sight, with no card over them.
    let isOpen: Bool
    @State private var notice: Notice?
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .task(id: isOpen && phase == .active) {
                guard isOpen, phase == .active else { return }
                while !Task.isCancelled {
                    let day = Day.of(.now), start = ContinuousClock.now
                    // Cut short when the book closes: the seconds so far still count.
                    try? await Task.sleep(for: .seconds(10))
                    let time = (ContinuousClock.now - start) / .seconds(1)
                    profile.person.habit.add(min(time, 15), on: day)
                }
            }
            .task(id: sight) {
                // Pages turned quickly are not read.
                guard sight.isActive, let verses = sight.verses, (try? await Task.sleep(for: .seconds(5))) != nil,
                      let book = sight.version.books.first(where: { $0.code == sight.book }) else { return }
                profile.person.habit.read(verses, of: book.code, in: BookText.verses(book, sight.version), on: Day.of(.now))
            }
            .onChange(of: progress) { old, new in
                guard old.isReady, new.isKept, !old.isKept, new.day == old.day else { return }
                notice = Notice(streak: profile.person.habit.streak(on: new.day),
                                seal: Seal.all.first { $0.count > old.best && $0.count <= new.best })
            }
            .overlay(alignment: .topLeading) { NoticeBanner(notice: $notice) }
            .onChange(of: plan, initial: true) { _, plan in
                // The reminders already set stay until the profile that asked for them is read.
                guard plan.isLoaded else { return }
                Reminders.plan(plan.isOn ? profile.person.habit : nil)
                if plan.isActive { Reminders.clear() }
            }
    }

    private var sight: Sight {
        Sight(verses: reader.visible, book: reader.place.book, version: reader.version, isActive: isOpen && phase == .active)
    }

    private var progress: Progress {
        let habit = profile.person.habit, today = Day.of(.now)
        return Progress(day: today, isReady: profile.person.isReady, isKept: habit.isKept(on: today), best: habit.best(on: today))
    }

    private var plan: Plan {
        let person = profile.person
        return Plan(goal: person.habit.goal, isOn: person.isReady && person.reminders,
                    isKept: person.habit.isKept(on: Day.of(.now)), isActive: phase == .active, isLoaded: profile.isLoaded)
    }
}

/// The lowest point the system covers at the top of the right margin, where the buttons are.
nonisolated func clockEnd(_ covered: [CGRect], in size: CGSize) -> CGFloat {
    covered.filter { $0.maxX > size.width - 70 && $0.minY < size.height / 2 }.map(\.maxY).max() ?? 0
}

/// A phone on its side has the camera halfway down the margin: the four buttons go two above it and two below.
nonisolated func buttonsFit(under clock: CGFloat, in height: CGFloat) -> Bool {
    max(clock, 24) + 4 * 44 + 3 * 12 + 24 <= height
}

private struct Pages: UIViewRepresentable {
    let reader: Reader
    let marks: Marks
    let pen: Pen
    let study: Study
    let ref: BookRef
    let covered: Bool
    let onStudy: (Stop?) -> Void

    func makeUIView(context: Context) -> BookView {
        let view = BookView(reader: reader, marks: marks, pen: pen)
        view.study = study
        ref.view = view
        return view
    }

    func updateUIView(_ view: BookView, context: Context) {
        // Reading them here is what makes SwiftUI call back when they change.
        _ = (reader.version, reader.size, reader.place, reader.look, reader.zoom, reader.stop, marks.all, study.isOpen, study.shown)
        // Under a card VoiceOver keeps to the card and the buttons, which also close it.
        view.isAccessibilityElement = !covered
        view.onStudy = onStudy
        view.follow()
    }
}

/// Paper, a little lighter than the page it lies on.
var card: Color { Color(Look.now.paper.card) }

private struct RoundButton: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? card : Color(BookText.ink))
            .frame(width: 44, height: 44)
            .background(selected ? Color(BookText.ink) : card, in: .circle)
            .overlay { Circle().strokeBorder(Color(BookText.ink).opacity(0.16)) }
            .shadow(color: Color(BookText.shade).opacity(0.14), radius: 3, y: 1)
            .contentShape(.circle)
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct Tucked: ViewModifier {
    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(bottomTrailingRadius: 14, topTrailingRadius: 14, style: .continuous)
        content
            .background(card)
            // It bends into the fold like the page under it.
            .overlay(alignment: .leading) {
                LinearGradient(colors: [Color(BookText.shade).opacity(0.22), Color(BookText.shade).opacity(0.05), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 18)
                    .allowsHitTesting(false)
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color(BookText.ink).opacity(0.12)) }
            .shadow(color: Color(BookText.shade).opacity(0.22), radius: 14, x: 3, y: 6)
            .accessibilityElement(children: .contain)
    }
}

private struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(card)
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color(BookText.ink).opacity(0.12)) }
            .shadow(color: Color(BookText.shade).opacity(0.22), radius: 22, y: 8)
            .accessibilityElement(children: .contain)
    }
}
