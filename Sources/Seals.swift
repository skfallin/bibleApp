import SwiftUI

/// A wax seal earned with a number of appointments in a row, and the passage it comes from.
nonisolated struct Seal: Equatable {
    let count: Int
    let name: String
    let symbol: String
    let place: Place
    let passage: String

    static let all = [
        Seal(count: 1, name: "Il seme", symbol: "leaf.fill", place: Place(book: "MAT", verse: 13031), passage: "Matteo 13:31"),
        Seal(count: 3, name: "La lampada", symbol: "flame.fill", place: Place(book: "PSA", verse: 119105), passage: "Salmi 119:105"),
        Seal(count: 7, name: "La colomba", symbol: "bird.fill", place: Place(book: "GEN", verse: 8011), passage: "Genesi 8:11"),
        Seal(count: 14, name: "Il pesce", symbol: "fish.fill", place: Place(book: "JOH", verse: 21006), passage: "Giovanni 21:6"),
        Seal(count: 30, name: "La stella", symbol: "star.fill", place: Place(book: "MAT", verse: 2010), passage: "Matteo 2:10"),
        Seal(count: 60, name: "Il monte", symbol: "mountain.2.fill", place: Place(book: "MAT", verse: 5014), passage: "Matteo 5:14"),
        Seal(count: 100, name: "La corona", symbol: "crown.fill", place: Place(book: "2TI", verse: 4008), passage: "2 Timoteo 4:8"),
        Seal(count: 200, name: "Il sole", symbol: "sun.max.fill", place: Place(book: "MAL", verse: 4002), passage: "Malachia 4:2"),
        Seal(count: 365, name: "L’arcobaleno", symbol: "rainbow", place: Place(book: "GEN", verse: 9013), passage: "Genesi 9:13"),
    ]
}

/// Wax pressed on paper, or only its outline while it is still to earn.
struct SealMark: View {
    let seal: Seal
    let isEarned: Bool

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let ink = Color(BookText.ink)
            ZStack {
                if isEarned {
                    let wax = Wax(seed: Double(seal.count))
                    wax.fill(Color(BookText.accent))
                        .overlay {
                            wax.fill(LinearGradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                        .shadow(color: ink.opacity(0.35), radius: side * 0.03, y: side * 0.02)
                    // The die leaves a round hollow, dark where its edge hides the light.
                    Circle().fill(.black.opacity(0.1))
                        .strokeBorder(LinearGradient(colors: [.black.opacity(0.35), .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: side * 0.02)
                        .padding(side * 0.15)
                } else {
                    Circle().strokeBorder(ink.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 4])).padding(side * 0.06)
                }
                Image(systemName: seal.symbol)
                    .font(.system(size: side * 0.32, weight: .medium))
                    .foregroundStyle(isEarned ? card : ink.opacity(0.35))
                    .shadow(color: .black.opacity(isEarned ? 0.4 : 0), radius: 0.5, y: 1)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A round drop with an uneven edge, a different one for each seal.
nonisolated private struct Wax: Shape {
    let seed: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width, rect.height) / 2
        for step in 0..<120 {
            let angle = Double(step) / 120 * 2 * .pi
            let edge = 0.94 + 0.03 * sin(3 * angle + seed) + 0.02 * sin(5 * angle + seed * 2) + 0.01 * sin(8 * angle + seed * 3)
            let point = CGPoint(x: rect.midX + cos(angle) * radius * edge, y: rect.midY + sin(angle) * radius * edge)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// The seals in the profile. An earned one opens its passage.
struct SealRow: View {
    let habit: Habit
    let open: (Place) -> Void
    @ScaledMetric(relativeTo: .footnote) private var width = 84

    var body: some View {
        let today = Day.of(.now), best = habit.best(on: today)
        let next = Seal.all.first { $0.count > best }
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Sigilli").font(.book(19)).accessibilityAddTraits(.isHeader)
                Text(next.map { hint($0, missing: $0.count - habit.streak(on: today)) } ?? "Li hai tutti.")
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Seal.all, id: \.count) { seal in
                        let isEarned = seal.count <= best
                        Button { open(seal.place) } label: { item(seal, isEarned: isEarned) }
                            .buttonStyle(PressedRow())
                            .allowsHitTesting(isEarned)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(seal.name)
                            .accessibilityValue(isEarned ? "Ottenuto, \(seal.passage)" : "Da ottenere, \(seal.goal)")
                            .accessibilityHint(isEarned ? "Apre il passo" : "")
                            .accessibilityRemoveTraits(isEarned ? [] : .isButton)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -20)
        }
    }

    private func hint(_ seal: Seal, missing: Int) -> String {
        "\(missing == 1 ? "Manca 1 appuntamento" : "Mancano \(missing) appuntamenti di fila") al prossimo. Quelli ottenuti restano, anche se salti."
    }

    private func item(_ seal: Seal, isEarned: Bool) -> some View {
        VStack(spacing: 2) {
            SealMark(seal: seal, isEarned: isEarned).frame(width: 64, height: 64).padding(.bottom, 4)
            Text(seal.name).font(.footnote.weight(.medium))
            Text(isEarned ? seal.passage : seal.goal).font(.caption).foregroundStyle(Color(BookText.ink).opacity(0.75))
        }
        .multilineTextAlignment(.center)
        .frame(width: width)
        .contentShape(.rect)
    }
}

private extension Seal {
    var goal: String { count == 1 ? "il primo" : "\(count) di fila" }
}

/// An appointment just kept, and the seal it brought if there is one.
struct Notice: Equatable {
    let id = UUID()
    let streak: Int
    let seal: Seal?
}

/// Shows a notice over the top of the page for a few seconds, without getting in the way of the reading.
struct NoticeBanner: View {
    @Binding var notice: Notice?
    @State private var isStamping = false
    /// The seal has touched the paper: the tap in the hand comes with it.
    @State private var isPressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            // On the left page when there are two.
            let width = BookView.isSpread(geometry.size) ? geometry.size.width / 2 : geometry.size.width
            ZStack(alignment: .top) {
                if let notice {
                    banner(notice)
                        .padding(.horizontal, 24)
                        .padding(.top, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .id(notice.id)
                }
            }
            .frame(width: width, alignment: .top)
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0), value: notice)
        }
        .allowsHitTesting(false)
        .sensoryFeedback(.impact(weight: .heavy), trigger: isPressed) { _, now in now }
        .task(id: notice?.id) {
            guard let notice else { return }
            isPressed = false
            let news = notice.seal.map { "Hai ottenuto un sigillo: \($0.name)" }
            AccessibilityNotification.Announcement([title, news, count(notice)].compactMap(\.self).joined(separator: ". ")).post()
            if notice.seal != nil {
                // The seal comes down once the paper has settled.
                try? await Task.sleep(for: .seconds(0.6))
                withAnimation(.easeIn(duration: 0.16), completionCriteria: .logicallyComplete) { isStamping = true } completion: { isPressed = true }
            }
            guard (try? await Task.sleep(for: .seconds(notice.seal == nil ? 4 : 6))) != nil else { return }
            self.notice = nil
            isStamping = false
        }
    }

    private var title: String { "Appuntamento mantenuto" }

    private func count(_ notice: Notice) -> String { notice.streak == 1 ? "Il primo della serie" : "\(notice.streak) di fila" }

    private func banner(_ notice: Notice) -> some View {
        HStack(spacing: 14) {
            if let seal = notice.seal {
                SealMark(seal: seal, isEarned: true)
                    .frame(width: 60, height: 60)
                    .scaleEffect(isStamping || reduceMotion ? 1 : 1.7)
                    .opacity(isStamping ? 1 : 0)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(notice.seal?.name ?? title).font(.book(19))
                Text(notice.seal == nil ? count(notice) : "Un nuovo sigillo, \(count(notice).lowercased())")
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color(BookText.ink))
        .padding(.leading, notice.seal == nil ? 20 : 12)
        .padding(.trailing, 20)
        .padding(.vertical, 12)
        .background(card, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color(BookText.ink).opacity(0.12)) }
        .shadow(color: Color(BookText.shade).opacity(0.2), radius: 14, y: 5)
    }
}
