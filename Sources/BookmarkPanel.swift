import SwiftUI
import UserNotifications

extension Marks {
    /// The saved pages that begin on the open ones.
    func savedPages(_ reader: Reader) -> [Mark] {
        all.filter { mark in
            mark.shape == .page && mark.version == reader.version && mark.book == reader.place.book
                && reader.visible?.contains(mark.start.verse) == true
        }
    }
}

/// Every marked passage in the order of the Bible, each with its note.
struct BookmarkPanel: View {
    let reader: Reader
    let marks: Marks
    let width: CGFloat
    /// Two pages are open.
    let spread: Bool
    let close: () -> Void
    /// The passage to bring into view.
    @State private var sought: Mark.ID?
    /// When each passage comes back with a notice.
    @State private var returns: [(mark: Mark, date: Date)] = []
    @State private var isRefused = false
    @FocusState private var writing: Mark.ID?
    @AccessibilityFocusState private var spoken: Spoken?
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL

    private enum Spoken { case title, undo }

    private static let books = Version.libera.books

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Segnalibro")
                    .font(iowan(24, bold: true))
                    .foregroundStyle(Color(BookText.ink))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($spoken, equals: .title)
                Spacer()
                if writing != nil {
                    Button { writing = nil } label: {
                        Text("Fatto").font(.body.weight(.semibold)).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(PressedRow())
                    .foregroundStyle(Color(BookText.accent))
                }
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 20)
            .padding(.top, 10)
            if writing == nil, !scrolls { stopRow; pageRow }
            line
            if marks.all.isEmpty {
                ViewThatFits(in: .vertical) {
                    empty
                    ScrollView { empty }
                }
            } else { list }
            if writing == nil, marks.removals > 0 { undoRow }
        }
        .task {
            // VoiceOver finds the title once the card is there.
            try? await Task.sleep(for: .milliseconds(400))
            spoken = .title
        }
        .task(id: phase) { returns = await Reminders.passages }
        .alert("Le notifiche sono spente", isPresented: $isRefused) {
            Button("Apri Impostazioni") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Per ricordarti un passo, l’app deve poterti mandare notifiche.") }
        .animation(motion, value: writing == nil)
        .animation(motion, value: marks.removals > 0)
        // Rows closing up are movement too.
        .animation(reduceMotion ? nil : motion, value: marks.all.map(\.id))
    }

    /// Very large letters need the whole card: the first row scrolls away with the rest.
    private var scrolls: Bool { type.isAccessibilitySize }

    private var motion: Animation { reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0) }

    private var line: some View {
        Rectangle().fill(Color(BookText.ink).opacity(0.12)).frame(height: 1)
    }

    // MARK: The open pages

    /// Back to where the reading stopped.
    @ViewBuilder private var stopRow: some View {
        if let stop = reader.stop, let book = Self.books.first(where: { $0.code == stop.book }) {
            let verse = stop.verse(in: reader.version) ?? stop.verse
            Button {
                reader.open(stop)
                close()
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.system(size: 19))
                        .frame(width: 22)
                        .foregroundStyle(Color(BookText.accent))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Riprendi da qui").font(iowan(18)).foregroundStyle(Color(BookText.ink))
                        Text("\(book.singular) \(verse.reference(to: verse))")
                            .font(iowan(15))
                            .foregroundStyle(Color(BookText.ink).opacity(0.7))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 8)
                .frame(minHeight: 52)
                .contentShape(.rect)
            }
            .buttonStyle(PressedRow())
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder private var pageRow: some View {
        if let visible = reader.visible, let book = Self.books.first(where: { $0.code == reader.place.book }) {
            let saved = marks.savedPages(reader), noted = saved.first { $0.note != nil }
            Button {
                if saved.isEmpty {
                    marks.change(to: marks.all + [Mark(
                        version: reader.version, book: book.code, start: Spot(verse: visible.lowerBound, word: 0),
                        end: Spot(verse: visible.upperBound, word: 0), shape: .page, ink: .black)])
                } else if let noted {
                    // One tap would lose what is written: the row with its note has the bin.
                    sought = noted.id
                } else { remove(saved) }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: saved.isEmpty ? "bookmark" : "bookmark.fill")
                        .font(.system(size: 19))
                        .frame(width: 22)
                        .foregroundStyle(Color(BookText.accent))
                        .contentTransition(.symbolEffect(.replace))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(saved.isEmpty ? (spread ? "Salva queste pagine" : "Salva questa pagina") : (spread ? "Pagine salvate" : "Pagina salvata"))
                            .font(iowan(18))
                            .foregroundStyle(Color(BookText.ink))
                        Text("\(book.singular) \(visible.lowerBound.reference(to: visible.upperBound))"
                            + (saved.isEmpty ? "" : noted == nil ? " · Togli" : " · Vai alla nota"))
                            .font(iowan(15))
                            .foregroundStyle(Color(BookText.ink).opacity(0.7))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 8)
                .frame(minHeight: 52)
                .contentShape(.rect)
            }
            .buttonStyle(PressedRow())
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
            .sensoryFeedback(.impact(weight: .light), trigger: saved.isEmpty) { _, isEmpty in !isEmpty }
        }
    }

    private var undoRow: some View {
        HStack {
            Text(marks.removals == 1 ? "Tolto dal segnalibro" : "\(marks.removals) tolti dal segnalibro").foregroundStyle(Color(BookText.ink).opacity(0.7))
            Spacer()
            Button {
                marks.undo()
            } label: { Text("Annulla").fontWeight(.semibold).frame(minWidth: 44, minHeight: 44).contentShape(.rect) }
                .buttonStyle(PressedRow())
                .accessibilityLabel("Annulla, rimetti nel segnalibro")
                .accessibilityFocused($spoken, equals: .undo)
                .foregroundStyle(Color(BookText.accent))
        }
        .font(.subheadline)
        .padding(.horizontal, 20)
        .background(Color(BookText.ink).opacity(0.05))
        .transition(.opacity)
    }

    private func remove(_ gone: [Mark]) {
        marks.remove(Set(gone.map(\.id)))
        AccessibilityNotification.Announcement("Tolto dal segnalibro. Annulla disponibile").post()
        spoken = .undo
    }

    // MARK: The passages

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            if scrolls { Group { stopRow; pageRow }.padding(.horizontal, -20) }
            Text("Ancora nessun passo").font(iowan(19)).foregroundStyle(Color(BookText.ink))
            Text("Quello che segni con la penna e le pagine che salvi si ritrovano qui. Accanto a ogni passo puoi scrivere una nota.")
                .font(iowan(16))
                .lineSpacing(3)
                .foregroundStyle(Color(BookText.ink).opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .padding(.bottom, 8)
    }

    private struct Shelf: Identifiable {
        let book: Book
        let entries: [Entry]
        var id: String { book.code }
    }

    private var shelves: [Shelf] {
        let byBook = Dictionary(grouping: marks.all, by: \.book)
        return Self.books.compactMap { book in
            byBook[book.code].map { Shelf(book: book, entries: Entry.all($0)) }
        }
    }

    private var list: some View {
        let shelves = shelves
        return ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if scrolls, writing == nil { stopRow; pageRow }
                    ForEach(shelves) { shelf in
                        Text(shelf.book.name)
                            .font(iowan(20))
                            .foregroundStyle(Color(BookText.accent))
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, 20)
                            .padding(.top, 18)
                        ForEach(shelf.entries) { entry in
                            row(entry, shelf.book)
                                .id(entry.id)
                                // A note growing under the keyboard is followed.
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
                                    if writing == entry.id { scroll.scrollTo(entry.id, anchor: .bottom) }
                                }
                                .transition(.opacity)
                            if entry.id != shelf.entries.last?.id { line.padding(.horizontal, 20) }
                        }
                    }
                }
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                // Where one is reading, not the start of the Bible.
                guard !scrolls, let here = shelves.first(where: { $0.id == reader.place.book })?.entries else { return }
                let verse = reader.visible?.lowerBound ?? reader.place.verse
                if let near = here.first(where: { $0.span.start.verse >= verse }) ?? here.last {
                    scroll.scrollTo(near.id, anchor: UnitPoint(x: 0, y: 0.25))
                }
            }
            // The keyboard shortens the card: the line being written stays above it.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
                if let writing { scroll.scrollTo(writing, anchor: .bottom) }
            }
            .onChange(of: writing) { _, writing in
                if let writing { withAnimation(reduceMotion ? nil : motion) { scroll.scrollTo(writing, anchor: .bottom) } }
            }
            .onChange(of: sought) {
                guard let id = sought else { return }
                withAnimation(reduceMotion ? nil : motion) { scroll.scrollTo(id, anchor: UnitPoint(x: 0, y: 0.25)) }
                sought = nil
            }
        }
    }

    private func row(_ entry: Entry, _ book: Book) -> some View {
        let mark = entry.span
        let passage = Passage.of(entry, width: width - 40 + size, size: size)
        let elsewhere = mark.version == reader.version ? nil : mark.version.name
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                writing = nil
                reader.open(mark)
                close()
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if mark.shape == .page {
                            Image(systemName: "bookmark.fill").font(.footnote).foregroundStyle(Color(BookText.accent))
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) { title(mark, elsewhere) }
                            VStack(alignment: .leading, spacing: 0) { title(mark, elsewhere) }
                        }
                    }
                    .padding(.trailing, 88)
                    .frame(minHeight: 44)
                    Image(uiImage: passage.image)
                        // The image has a margin for what sticks out of the words.
                        .padding(.horizontal, -size / 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(PressedRow())
            .accessibilityLabel([ "\(book.singular) \(mark.verses)", elsewhere, entry.kind, passage.text].compactMap { $0 }.joined(separator: ". "))
            .accessibilityHint("Apre il passo")
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 0) {
                    clock(entry, "\(book.singular) \(mark.verses)", passage.text)
                    Button { remove(entry.marks) } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 15))
                            .foregroundStyle(Color(BookText.ink).opacity(0.6))
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(PressedRow())
                    .accessibilityLabel("Togli \(book.singular) \(mark.verses), \(entry.kind)")
                }
                .padding(.trailing, -13)
            }
            NoteField(id: entry.id, note: entry.note ?? "", name: "\(book.singular) \(mark.verses)", writing: $writing) {
                marks.write($0, on: Set(entry.marks.map(\.id)))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    /// Asks when to be sent back to the passage.
    private func clock(_ entry: Entry, _ name: String, _ text: String) -> some View {
        let date = returns.filter { entry.holds($0.mark) && $0.date > .now }.map(\.date).min()
        let when = date?.formatted(Date.FormatStyle(locale: Locale(identifier: "it_IT")).weekday(.wide).day().month(.wide).hour().minute())
        return Menu {
            Section(when.map { "Ti avviso \($0)" } ?? "Ricordami di tornare qui") {
                ForEach(Reminders.Wait.allCases, id: \.self) { wait in
                    Button(wait.rawValue) { remind(entry, name, text, wait) }
                }
            }
            if date != nil {
                Button("Togli il promemoria", systemImage: "bell.slash", role: .destructive) {
                    Reminders.forget(returns.map(\.mark).filter(entry.holds).map(\.id))
                    returns.removeAll { entry.holds($0.mark) }
                }
            }
        } label: {
            Image(systemName: date == nil ? "clock" : "clock.fill")
                .font(.system(size: 15))
                .foregroundStyle(date == nil ? Color(BookText.ink).opacity(0.6) : Color(BookText.accent))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .menuOrder(.fixed)
        // Without a style of its own the system lays a grey shape under it when buttons have to show their shape.
        .menuStyle(.button)
        .buttonStyle(PressedRow())
        .accessibilityLabel("Ricordami \(name)")
        .accessibilityValue(when ?? "")
    }

    private func remind(_ entry: Entry, _ name: String, _ text: String, _ wait: Reminders.Wait) {
        Task {
            guard await Reminders.ask() else { return isRefused = true }
            let date = wait.date(from: .now)
            guard let request = try? Reminders.request(for: entry.span, called: name, text: text, at: date),
                  (try? await UNUserNotificationCenter.current().add(request)) != nil else { return }
            Reminders.forget(returns.map(\.mark).filter { entry.holds($0) && $0.id != entry.id }.map(\.id))
            returns.removeAll { entry.holds($0.mark) }
            returns.append((entry.span, date))
            AccessibilityNotification.Announcement("Promemoria: \(wait.rawValue)").post()
        }
    }

    @ViewBuilder private func title(_ mark: Mark, _ elsewhere: String?) -> some View {
        Text(mark.verses).font(iowan(17, bold: true)).foregroundStyle(Color(BookText.ink))
        if let elsewhere {
            Text(elsewhere).font(iowan(14)).foregroundStyle(Color(BookText.ink).opacity(0.7))
        }
    }
}

/// A line to write on. What is written is kept as soon as the hand leaves it.
private struct NoteField: View {
    let id: Mark.ID
    let note: String
    let name: String
    var writing: FocusState<Mark.ID?>.Binding
    let write: (String) -> Void
    @State private var draft: String
    @Environment(\.scenePhase) private var phase

    init(id: Mark.ID, note: String, name: String, writing: FocusState<Mark.ID?>.Binding, write: @escaping (String) -> Void) {
        self.id = id
        self.note = note
        self.name = name
        self.writing = writing
        self.write = write
        _draft = State(initialValue: note)
    }

    var body: some View {
        TextField("Nota", text: $draft,
                  prompt: Text("Aggiungi una nota").foregroundStyle(Color(BookText.ink).opacity(0.7)), axis: .vertical)
            .font(.custom("IowanOldStyle-Italic", size: 16, relativeTo: .body))
            .foregroundStyle(Color(BookText.ink))
            .tint(Color(BookText.accent))
            .focused(writing, equals: id)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .onTapGesture { writing.wrappedValue = id }
            .accessibilityLabel("Nota su \(name)")
            .onChange(of: writing.wrappedValue == id) { _, here in if !here { save() } }
            .onChange(of: phase) { if phase != .active { save() } }
            .onChange(of: note) { if writing.wrappedValue != id { draft = note } }
            .onDisappear { save() }
    }

    /// Only what was changed by hand: the notes of several marks stay each on its own until then.
    private func save() { if draft != note { write(draft) } }
}

private func iowan(_ size: CGFloat, bold: Bool = false) -> Font {
    .custom(bold ? "IowanOldStyle-Bold" : "IowanOldStyle-Roman", size: size, relativeTo: .body)
}
