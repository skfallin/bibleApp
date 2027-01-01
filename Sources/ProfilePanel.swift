import SwiftUI

/// Who reads and how it is going, at the top of the index.
struct ProfileRow: View {
    let profile: Profile
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let person = profile.person
        let name = person.name.trimmingCharacters(in: .whitespaces)
        // Coming back the day after, the row says today's things.
        let _ = phase
        HStack(spacing: 12) {
            Avatar(id: person.avatar).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(name.isEmpty ? "Il tuo profilo" : name).font(.book(19)).lineLimit(2)
                Text(person.habit.status(on: Day.of(.now)))
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Text("\(person.habit.streak(on: Day.of(.now)))").font(.book(24, .title2)).monospacedDigit()
                Text("di fila").font(.caption).foregroundStyle(Color(BookText.ink).opacity(0.75))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(person.habit.streakText(on: Day.of(.now)))
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(BookText.ink).opacity(0.55))
        }
        .foregroundStyle(Color(BookText.ink))
        .multilineTextAlignment(.leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .contentShape(.rect)
    }
}

nonisolated extension Habit {
    func status(on today: Int) -> String {
        let read = goal.chapters == nil ? Int((seconds[today] ?? 0) / 60) : chapters[today]?.count ?? 0
        if !isKept(on: today), next(on: today) == today || read > 0 {
            return "Oggi: \(min(read, goal.chapters ?? goal.minutes)) di \(goal.amount)"
        }
        return "Prossimo: \(Day.name(next(on: today), from: today)) \(goal.atTime)"
    }

    /// When it begins, for who is choosing the goal.
    func opening(at date: Date) -> String {
        let today = Day.of(date), first = next(on: today)
        let now = Calendar.current.dateComponents([.hour, .minute], from: date)
        let isLate = first == today && now.hour! * 60 + now.minute! >= goal.hour * 60 + goal.minute
        return isLate
            ? "Comincia oggi, hai fino a mezzanotte: \(goal.amount), \(goal.rhythm)."
            : "Comincia \(Day.name(first, from: today)) \(goal.atTime): \(goal.amount), \(goal.rhythm). Vale a qualsiasi ora di quel giorno."
    }

    func streakText(on today: Int) -> String {
        switch streak(on: today) {
        case 0: "La serie comincia dal prossimo appuntamento"
        case 1: "1 appuntamento mantenuto"
        case let n: "\(n) appuntamenti di fila"
        }
    }
}

private extension Cloud.Backup {
    var text: String {
        switch self {
        case .off: "Spenta. Attiva iCloud per Bibbia nelle Impostazioni di iPhone: segni, note e profilo torneranno anche su un altro iPhone."
        case .paused: "Ferma, perché hai eliminato i dati di Bibbia da iCloud. Riprende quando accedi di nuovo a iCloud."
        case .full: "Ferma, perché lo spazio su iCloud è finito. Segni e note restano su questo iPhone."
        case .waiting: "Le ultime modifiche non sono ancora su iCloud. Partono da sole appena possibile."
        case .saved: "Segni, note e profilo sono al sicuro nel tuo iCloud."
        }
    }
}

struct ProfilePanel: View {
    #if STORE
    private static let versionsHint = "Scopri cosa sono e nascondi quelle che non leggi."
    #else
    private static let versionsHint = "Scopri cosa sono, nascondi quelle che non leggi o importane una tua."
    #endif
    let reader: Reader
    let profile: Profile
    let pen: Pen
    let open: (Place) -> Void
    let back: () -> Void
    @Environment(Cloud.self) private var cloud
    @State private var choosesFace = false
    @State private var showsVersions = false
    /// nil until iOS has asked.
    @State private var isAllowed: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL

    var body: some View {
        // The profile stays where it was, for when the versions close.
        ZStack {
            settings.opacity(showsVersions ? 0 : 1).accessibilityHidden(showsVersions)
            if showsVersions { VersionsPanel(reader: reader) { show(false) }.transition(.opacity) }
        }
    }

    private func show(_ versions: Bool) {
        withAnimation(.easeOut(duration: 0.2)) { showsVersions = versions } completion: {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    private var settings: some View {
        @Bindable var profile = profile
        @Bindable var pen = pen
        return VStack(alignment: .leading, spacing: 0) {
            Button(action: back) {
                Label("Indice", systemImage: "chevron.left").font(.body.weight(.medium)).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(PressedRow())
            .padding(.horizontal, 20)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    face
                    if choosesFace { AvatarGrid(profile: profile).transition(.opacity) }
                    SealRow(habit: profile.person.habit, open: open)
                    GoalForm(profile: profile)
                    reminders($profile.person.reminders)
                    pencil($pen.pencilOnly)
                    versions
                    backup
                    privacy
                    credits
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(Color(BookText.ink))
        .accessibilityAction(.escape, back)
        .task(id: phase) { isAllowed = await Reminders.isAllowed }
        .task(id: phase) { if phase == .active { await cloud.check() } }
    }

    private var face: some View {
        HStack(spacing: 14) {
            Button {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) { choosesFace.toggle() }
            } label: {
                Avatar(id: profile.person.avatar, isAlive: true).frame(width: 92, height: 92).contentShape(.rect)
            }
            .buttonStyle(PressedRow())
            .accessibilityLabel("Cambia volto")
            .accessibilityValue(Avatars.all.first { $0.id == profile.person.avatar }?.name ?? "")
            VStack(alignment: .leading, spacing: 6) {
                NameField(profile: profile)
                Text(profile.person.habit.streakText(on: Day.of(.now)))
                    .font(.subheadline)
                    .foregroundStyle(Color(BookText.ink).opacity(0.8))
            }
        }
    }

    @ViewBuilder private func reminders(_ isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: isOn) { Text("Promemoria").font(.book(19)) }
                .tint(Color(BookText.accent))
                .onChange(of: isOn.wrappedValue) { _, on in
                    if on { Task { isAllowed = await Reminders.ask() } }
                }
            if isOn.wrappedValue, isAllowed == false {
                Text("iPhone non lascia passare le notifiche di questa app. La serie si conta lo stesso.")
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
                Button("Apri Impostazioni") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .buttonStyle(Chip(selected: false))
            }
        }
    }

    private func pencil(_ isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: isOn) { Text("Scrivo con Apple Pencil").font(.book(19)) }
                .tint(Color(BookText.accent))
            Text(isOn.wrappedValue ? "Scrive solo la Pencil, il dito sfoglia." : "Con la penna accesa si disegna con il dito.")
                .font(.footnote)
                .foregroundStyle(Color(BookText.ink).opacity(0.75))
        }
    }

    private var versions: some View {
        Button { show(true) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Versioni della Bibbia").font(.book(19))
                    Text(Self.versionsHint)
                        .font(.footnote)
                        .foregroundStyle(Color(BookText.ink).opacity(0.75))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(BookText.ink).opacity(0.55))
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(PressedRow())
        .accessibilityElement(children: .combine)
    }

    private var backup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Copia su iCloud").font(.book(19))
            Text(cloud.backup.text)
                .font(.footnote)
                .foregroundStyle(Color(BookText.ink).opacity(0.75))
        }
        .accessibilityElement(children: .combine)
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Privacy").font(.book(19)).accessibilityAddTraits(.isHeader)
            Text("Nessun account, nessuna pubblicità, nessun tracciamento. Chi ha fatto l’app non riceve i tuoi dati.")
                .font(.footnote)
                .foregroundStyle(Color(BookText.ink).opacity(0.75))
            Link("Leggi l’informativa", destination: URL(string: "https://github.com/skfallin/bibleApp/blob/main/PRIVACY.md")!)
                .buttonStyle(Chip(selected: false))
        }
    }

    /// The names, the links and the changes that the licences ask for. The whole of it is in CREDITS.md.
    private static let credits: [LocalizedStringKey] = [
        "**Riveduta**, **Diodati** e **Bibbia della libertà**: pubblico dominio, da [eBible.org](https://ebible.org).",
        "**Nuova Traduzione Aperta**, derivata dalla Open Translation Bible, edizione italiana: [sito](https://nta-nuova-traduzione-aperta.github.io), licenza [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Testo convertito per l’app, senza titoli di sezione e note.",
        "**Bibbia Aperta**, Open Translation Bible, edizione italiana: [sito](https://openbible.uk), licenza [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Testo convertito per l’app, senza titoli.",
        "**Parole greche**: [MACULA Greek](https://github.com/Clear-Bible/macula-greek), © Biblica, licenza [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Convertite e abbinate ai versetti della Riveduta.",
        "**Parole ebraiche e aramaiche**: [STEPBible.org](https://github.com/STEPBible/STEPBible-Data), Tyndale House, Cambridge, licenza [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Convertite, abbinate ai versetti della Riveduta e senza segni di cantillazione.",
        "**Passi collegati**: [OpenBible.info](https://www.openbible.info/labs/cross-references/), licenza [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Solo i 20 più votati per versetto.",
        "**Parole di Gesù**: dalla World English Bible, pubblico dominio, da [eBible.org](https://ebible.org).",
        "**Volti**: Winkfold, © 2026 Aditya (adityakodez), licenza MIT:",
    ]

    private var credits: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.credits.indices, id: \.self) { Text(Self.credits[$0]).tint(Color(BookText.accent)) }
                Text(Avatars.file("LICENSE", "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "").font(.caption)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        } label: {
            Text("Testi, crediti e licenze").font(.book(19))
        }
        .multilineTextAlignment(.leading)
        .tint(Color(BookText.ink).opacity(0.75))
    }
}
