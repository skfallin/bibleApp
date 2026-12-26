import SwiftUI

/// Six pages to turn before the first one of the book. Every answer has a default, so all of them can just be turned.
struct FirstRun: View {
    let profile: Profile
    let pen: Pen
    let book: BookRef
    @State private var step = 0
    @State private var pace: Pace?
    @State private var writesWithPencil = false
    @State private var isAsking = false

    private static let count = 6

    var body: some View {
        GeometryReader { geometry in
            let safe = geometry.safeAreaInsets
            FlipBook(step: $step, count: Self.count, page: { AnyView(page($0, safe).id($0)) }, book: book, finish: finish)
                .ignoresSafeArea()
        }
        .ignoresSafeArea(.keyboard)
    }

    private func finish() {
        if writesWithPencil { pen.pencilOnly = true }
        // The last page may still be fading when the profile comes from iCloud, with its history.
        guard !profile.person.isReady else { return }
        // The first appointment counts from the day the book is opened.
        profile.person.habit = Habit(goal: profile.person.habit.goal, from: Day.of(.now))
        profile.person.isReady = true
    }

    // MARK: Layout

    @ViewBuilder private func page(_ step: Int, _ safe: EdgeInsets) -> some View {
        GeometryReader { geometry in
            let size = geometry.size
            let top = max(safe.top, 40), bottom = max(safe.bottom, 24)
            if BookView.isSpread(size) {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        column { words(step, spread: true) }
                        folio(step)
                    }
                    .padding(.leading, max(safe.leading, 24) + 32)
                    .padding(.trailing, 52)
                    .padding(.top, top)
                    .padding(.bottom, bottom)
                    .frame(width: size.width / 2)
                    .ignoresSafeArea(.keyboard)
                    VStack(spacing: 16) {
                        column { answers(step) }
                        HStack {
                            back(step)
                            Spacer()
                            next(step)
                        }
                        .modifier(Footer())
                    }
                    .padding(.leading, 52)
                    .padding(.trailing, max(safe.trailing, 24) + 20)
                    .padding(.top, top)
                    .padding(.bottom, bottom)
                    .frame(width: size.width / 2)
                }
            } else {
                VStack(spacing: 12) {
                    column {
                        VStack(alignment: .leading, spacing: 28) {
                            words(step, spread: false)
                            answers(step)
                        }
                    }
                    HStack(spacing: 8) {
                        HStack { back(step) }.frame(maxWidth: .infinity, alignment: .leading)
                        folio(step).fixedSize()
                        HStack { next(step) }.frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .modifier(Footer())
                }
                .padding(.leading, max(safe.leading, 28))
                .padding(.trailing, max(safe.trailing, 28))
                .padding(.top, max(safe.top, 24))
                .padding(.bottom, max(safe.bottom, 16))
            }
        }
        .foregroundStyle(Color(BookText.ink))
    }

    /// In the middle of the page while it fits, scrolling when it does not.
    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            content().frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
        }
        .modifier(FadesBelow())
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.automatic)
        .scrollDismissesKeyboard(.interactively)
    }

    private func folio(_ step: Int) -> some View {
        Text("\(step + 1) di \(Self.count)")
            .font(.book(15, .footnote))
            .foregroundStyle(Color(BookText.ink).opacity(0.7))
            .accessibilityLabel("Pagina \(step + 1) di \(Self.count)")
    }

    @ViewBuilder private func back(_ step: Int) -> some View {
        if step > 0 {
            Button { self.step = step - 1 } label: {
                Text("Indietro").font(.body.weight(.medium)).frame(minHeight: 48).contentShape(.rect)
            }
            .buttonStyle(PressedRow())
        }
    }

    @ViewBuilder private func next(_ step: Int) -> some View {
        // The last page is turned by its answer.
        if step < Self.count - 1 {
            Button("Avanti") { self.step = step + 1 }.buttonStyle(Pill())
        }
    }

    // MARK: Words

    private var name: String { profile.person.name.trimmingCharacters(in: .whitespaces) }

    private func title(_ step: Int) -> String {
        switch step {
        case 0: "Questa è la tua Bibbia."
        case 1: name.isEmpty ? "Scegli un volto" : "\(name), scegli un volto"
        case 2: "Quanto leggi, oggi?"
        case 3: "Il tuo appuntamento"
        case 4: "Con cosa scrivi?"
        default: "Te lo ricordo io?"
        }
    }

    private func text(_ step: Int) -> String {
        let goal = profile.person.habit.goal
        return switch step {
        case 0: "Si sfoglia con un dito, come un libro di carta. Prima di aprirla bastano sei pagine: puoi cambiare tutto anche dopo."
        case 1: "Lo trovi nell’indice, accanto agli appuntamenti che hai mantenuto."
        case 2: "Serve a proporti un ritmo. Nella pagina dopo lo aggiusti come vuoi."
        case 3: profile.person.habit.opening(at: .now)
        case 4: "Sulle pagine puoi cerchiare, sottolineare ed evidenziare. Con Apple Pencil le dita restano libere per sfogliare e ingrandire."
        default: "Un avviso \(goal.atTime), nei giorni che hai scelto. Se hai già letto non arriva."
        }
    }

    private func words(_ step: Int, spread: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if step > 0 {
                let side: CGFloat = step == 1 ? (spread ? 190 : 120) : (spread ? 104 : 72)
                Avatar(id: profile.person.avatar, isAlive: true)
                    .frame(width: side, height: side)
            }
            Text(title(step))
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .font(.book(spread ? 40 : 34, .largeTitle))
                .tracking(-0.5)
                .accessibilityAddTraits(.isHeader)
            Text(text(step))
                .font(.book(19))
                .lineSpacing(4)
                .foregroundStyle(Color(BookText.ink).opacity(0.8))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Answers

    @ViewBuilder private func answers(_ step: Int) -> some View {
        switch step {
        case 0:
            VStack(alignment: .leading, spacing: 10) {
                Text("Come ti chiami?").font(.book(22, .title3))
                NameField(profile: profile, label: .next) { self.step = 1 }
                Text("Il nome resta su questo iPhone e nel tuo iCloud.")
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
            }
        case 1:
            AvatarGrid(profile: profile)
        case 2:
            VStack(spacing: 0) {
                ForEach(Pace.allCases, id: \.self) { item in
                    if item != .starting { Divider() }
                    option(item.name, "\(item.goal.amount), \(item.goal.rhythm)", selected: pace == item) {
                        pace = item
                        var goal = profile.person.habit.goal
                        goal.every = item.goal.every
                        goal.minutes = item.goal.minutes
                        goal.chapters = nil
                        profile.person.habit.change(to: goal, on: Day.of(.now))
                    }
                }
            }
        case 3:
            GoalForm(profile: profile)
        case 4:
            VStack(spacing: 0) {
                option("Con il dito", "Tocchi la penna e disegni sulla pagina", selected: !writesWithPencil) { writesWithPencil = false }
                Divider()
                option("Con Apple Pencil", "Scrive solo la Pencil, il dito sfoglia", selected: writesWithPencil) { writesWithPencil = true }
            }
        default:
            VStack(spacing: 12) {
                Button("Sì, ricordamelo") { remind() }.buttonStyle(Pill(wide: true))
                Button("No, grazie") {
                    profile.person.reminders = false
                    self.step = Self.count
                }
                .buttonStyle(Pill(wide: true, filled: false))
                Text("iPhone ti chiederà il permesso di mandare notifiche.")
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .disabled(isAsking)
        }
    }

    private func remind() {
        isAsking = true
        // Kept even if iOS says no: the profile then shows how to allow it.
        profile.person.reminders = true
        Task {
            _ = await Reminders.ask()
            isAsking = false
            step = Self.count
        }
    }

    private func option(_ title: String, _ detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.book(22, .title3))
                    Text(detail).font(.subheadline).foregroundStyle(Color(BookText.ink).opacity(0.75))
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color(BookText.accent))
                    .opacity(selected ? 1 : 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(PressedRow())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

nonisolated extension Pace {
    var name: String {
        switch self {
        case .starting: "Comincio adesso"
        case .sometimes: "Leggo ogni tanto"
        case .often: "Leggo spesso"
        }
    }
}

/// A line to write on.
struct NameField: View {
    @Bindable var profile: Profile
    var label = SubmitLabel.done
    var submit: () -> Void = {}

    var body: some View {
        TextField("Nome", text: $profile.person.name, prompt: Text("Il tuo nome").foregroundStyle(Color(BookText.ink).opacity(0.7)))
            .font(.book(24, .title2))
            .textContentType(.givenName)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(label)
            .onSubmit(submit)
            .tint(Color(BookText.accent))
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) { Color(BookText.ink).opacity(0.5).frame(height: 1) }
    }
}

struct Pill: ButtonStyle {
    var wide = false
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(filled ? card : Color(BookText.ink))
            .padding(.horizontal, 26)
            .padding(.vertical, 12)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 48)
            .background(Color(BookText.ink).opacity(filled ? 1 : 0.07), in: .rect(cornerRadius: 24))
            .contentShape(.rect(cornerRadius: 24))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// One row of short words: past this size they would break, and leave no room for the page.
private struct Footer: ViewModifier {
    func body(content: Content) -> some View {
        content.lineLimit(1).minimumScaleFactor(0.7).dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// The last lines fade while there is more to scroll to, which a clean cut between two rows would hide.
private struct FadesBelow: ViewModifier {
    @State private var hasMore = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentSize.height - $0.contentOffset.y - $0.containerSize.height > 8
            } action: { hasMore = $1 }
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(hasMore ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 56)
                }
            }
    }
}
