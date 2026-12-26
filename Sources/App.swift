import SwiftUI

@main
struct BibbiaApp: App {
    @State private var reader = Reader()

    var body: some Scene {
        WindowGroup {
            ReadingView(reader: reader)
                .preferredColorScheme(.light)
        }
    }
}

/// The book, its buttons in the margin and the card a button opens.
private struct ReadingView: View {
    private enum Panel { case text, index }

    let reader: Reader
    @State private var panel: Panel?
    /// Where the clock's column ends. It grows when a timer or another activity joins the clock.
    @State private var clockBottom: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let safe = geometry.safeAreaInsets
            let size = CGSize(width: geometry.size.width + safe.leading + safe.trailing,
                              height: geometry.size.height + safe.top + safe.bottom)
            // The clock takes a side of the screen and leaves a wide margin there, or sits above the page.
            let column = max(safe.leading, safe.trailing) >= 60
            // The open book has room for the buttons under the clock; elsewhere they take the bottom corner.
            let top = column && BookView.isSpread(size)
            ZStack(alignment: top ? .topTrailing : .bottomTrailing) {
                Pages(reader: reader, covered: panel != nil)
                Color(BookText.ink).opacity(panel == nil ? 0 : 0.12)
                    .onTapGesture { show(nil) }
                    .allowsHitTesting(panel != nil)
                    .accessibilityHidden(true)
                card(in: size, column: column, top: top, bottom: safe.bottom)
                buttons(column: column)
                    .padding(.top, top ? max(clockBottom, 24) : 0)
                    .padding(.trailing, column ? 26 : 20)
                    .padding(.bottom, max(safe.bottom, column ? 24 : 12))
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .onGeometryChange(for: CGFloat.self) { page in
                clockEnd(page.reservedRegions(kind: .occlusion).map(\.frame), in: page.size)
            } action: { bottom in
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) { clockBottom = bottom }
            }
        }
        .background(Color(BookLayout.paper))
    }

    private func buttons(column: Bool) -> some View {
        let layout = column ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            button(.text, "Testo e versione") { Text("Aa").font(.system(size: 17, weight: .semibold)) }
            button(.index, "Indice") { Image(systemName: "list.bullet").font(.system(size: 17, weight: .semibold)) }
        }
    }

    private func button(_ target: Panel, _ name: String, @ViewBuilder icon: () -> some View) -> some View {
        Button { show(panel == target ? nil : target) } label: { icon() }
            .buttonStyle(RoundButton(selected: panel == target))
            .accessibilityLabel(name)
            .accessibilityAddTraits(panel == target ? .isSelected : [])
            .accessibilityShowsLargeContentViewer { icon(); Text(name) }
    }

    @ViewBuilder private func card(in size: CGSize, column: Bool, top: Bool, bottom: CGFloat) -> some View {
        // Over the right page when there are two, clear of the buttons either way.
        let spread = BookView.isSpread(size)
        let width = min(spread ? size.width / 2 - 92 : size.width - (column ? 90 : 24), 440)
        Group {
            switch panel {
            case .index:
                IndexPanel(reader: reader) { show(nil) }
                    .frame(width: width)
                    .modifier(Card())
                    .transition(growing(from: top ? UnitPoint(x: 1, y: 0.25) : .bottomTrailing))
            case .text:
                TextPanel(reader: reader)
                    .frame(width: min(width, 340))
                    .modifier(Card())
                    .transition(growing(from: top ? UnitPoint(x: 1, y: 0.1) : .bottomTrailing))
            case nil:
                EmptyView()
            }
        }
        .accessibilityAction(.escape) { show(nil) }
        .padding(.top, column ? 24 : 84)
        .padding(.bottom, column ? 24 : max(bottom, 12) + 56)
        .padding(.trailing, column ? 78 : 12)
    }

    private func growing(from anchor: UnitPoint) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.9, anchor: anchor).combined(with: .opacity)
    }

    private func show(_ target: Panel?) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0)) { panel = target }
    }
}

/// The lowest point the system covers at the top of the right margin, where the buttons are.
nonisolated func clockEnd(_ covered: [CGRect], in size: CGSize) -> CGFloat {
    covered.filter { $0.maxX > size.width - 70 && $0.minY < size.height / 2 }.map(\.maxY).max() ?? 0
}

private struct Pages: UIViewRepresentable {
    let reader: Reader
    let covered: Bool

    func makeUIView(context: Context) -> BookView { BookView(reader: reader) }

    func updateUIView(_ view: BookView, context: Context) {
        // Reading them here is what makes SwiftUI call back when they change.
        _ = (reader.version, reader.size, reader.place)
        // Under a card VoiceOver keeps to the card and the buttons, which also close it.
        view.isAccessibilityElement = !covered
        view.follow()
    }
}

/// Paper, a little lighter than the page it lies on.
private let card = Color(red: 0.984, green: 0.962, blue: 0.922)

private struct RoundButton: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? card : Color(BookText.ink))
            .frame(width: 44, height: 44)
            .background(selected ? Color(BookText.ink) : card, in: .circle)
            .overlay { Circle().strokeBorder(Color(BookText.ink).opacity(0.16)) }
            .shadow(color: Color(BookText.ink).opacity(0.14), radius: 3, y: 1)
            .contentShape(.circle)
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(card)
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color(BookText.ink).opacity(0.12)) }
            .shadow(color: Color(BookText.ink).opacity(0.22), radius: 22, y: 8)
            .accessibilityElement(children: .contain)
    }
}
