import SwiftUI

/// The tools of the pen, in one strip as in Notes.
struct PenBar: View {
    let pen: Pen
    let marks: Marks
    /// Where the pen's own button has given way to the bar, the bar puts the pen down.
    let closes: Bool

    var body: some View {
        HStack(spacing: 0) {
            tool(.pen, "pencil.tip", "Penna")
            tool(.highlighter, "highlighter", "Evidenziatore")
            tool(.eraser, "eraser", "Gomma")
            divider
            ForEach(Ink.allCases, id: \.self, content: dot)
            divider
            item("arrow.uturn.backward", "Annulla") { marks.undo() }
                .disabled(!marks.canUndo)
            if pen.hasPencil {
                item("hand.draw", "Disegna anche con il dito", selected: !pen.pencilOnly) { pen.pencilOnly.toggle() }
            }
            if closes { item("checkmark", "Fine") { pen.isOn = false } }
        }
        .padding(.horizontal, 6)
        .background(card, in: .capsule)
        .overlay { Capsule().strokeBorder(Color(BookText.ink).opacity(0.14)) }
        .shadow(color: Color(BookText.ink).opacity(0.18), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Strumenti della penna")
    }

    private var divider: some View {
        Rectangle().fill(Color(BookText.ink).opacity(0.14)).frame(width: 1, height: 22).padding(.horizontal, 3)
    }

    private func tool(_ tool: Tool, _ symbol: String, _ name: String) -> some View {
        item(symbol, name, selected: pen.tool == tool) { pen.tool = tool }
    }

    private func item(_ symbol: String, _ name: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(selected ? card : Color(BookText.ink))
                .frame(width: 34, height: 34)
                .background(Color(BookText.ink).opacity(selected ? 1 : 0), in: .circle)
        }
        .buttonStyle(BarButton())
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Image(systemName: symbol); Text(name) }
    }

    private func dot(_ ink: Ink) -> some View {
        let felt = pen.tool == .highlighter, selected = pen.tool != .eraser && pen.ink == ink
        return Button { pen.ink = ink } label: {
            Circle()
                .fill(Color(felt ? ink.felt : ink.colour))
                .overlay { Circle().strokeBorder(Color(BookText.ink).opacity(0.18)) }
                .frame(width: 20, height: 20)
                .padding(3)
                .overlay { Circle().strokeBorder(Color(BookText.ink), lineWidth: 1.5).opacity(selected ? 1 : 0) }
        }
        .buttonStyle(BarButton())
        .disabled(pen.tool == .eraser)
        .accessibilityLabel(ink.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(ink.name) }
    }
}

private struct BarButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? 1 : 0.3)
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .frame(minWidth: 26, maxWidth: 44, minHeight: 46)
            .contentShape(.rect)
    }
}

private extension Ink {
    var name: String {
        switch self {
        case .black: "Nero"
        case .red: "Rosso"
        case .blue: "Blu"
        case .green: "Verde"
        case .yellow: "Giallo"
        }
    }
}
