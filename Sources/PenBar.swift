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
                .padding(.trailing, 4)
            ForEach(Ink.allCases, id: \.self, content: dot)
            item("arrow.uturn.backward", "Annulla") { marks.undo() }
                .disabled(!marks.canUndo)
            if pen.hasPencil {
                item("hand.draw", "Disegna anche con il dito", selected: !pen.pencilOnly) { pen.pencilOnly.toggle() }
                    .accessibilityAddTraits(.isToggle)
            }
            if closes { item("checkmark", "Fine") { pen.isOn = false } }
        }
        .padding(.horizontal, 6)
        .background(card, in: .capsule)
        .overlay { Capsule().strokeBorder(Color(BookText.ink).opacity(0.14)) }
        .shadow(color: Color(BookText.shade).opacity(0.18), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Strumenti della penna")
    }

    /// Each with what it leaves on the paper: a thin line of ink, or a wide stripe of felt.
    private func tool(_ tool: Tool, _ symbol: String, _ name: String) -> some View {
        let selected = pen.tool == tool
        return Button { pen.tool = tool } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).frame(height: 22)
                .background(alignment: .bottom) {
                    if tool == .highlighter { sample(pen.ink(of: tool).felt, 10) }
                }
                .overlay(alignment: .bottom) {
                    if tool == .pen { sample(pen.ink(of: tool).colour, 2).offset(y: 1) }
                }
                .foregroundStyle(Color(BookText.ink))
                .frame(width: 42, height: 42)
                .background(Color(BookText.ink).opacity(selected ? 0.13 : 0), in: .rect(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color(BookText.ink), lineWidth: 1.5).opacity(selected ? 1 : 0) }
        }
        .buttonStyle(BarButton())
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Image(systemName: symbol); Text(name) }
    }

    private func sample(_ colour: UIColor, _ height: CGFloat) -> some View {
        Capsule().fill(Color(colour)).frame(width: 28, height: height)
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
        return Button {
            // A colour is asked for to write with.
            if pen.tool == .eraser { pen.tool = .pen }
            pen.ink = ink
        } label: {
            Circle()
                .fill(Color(felt ? ink.felt : ink.colour))
                .overlay { Circle().strokeBorder(Color(BookText.ink).opacity(felt ? 0.45 : 0.18)) }
                .frame(width: 20, height: 20)
                .padding(3)
                .overlay { Circle().strokeBorder(Color(BookText.ink), lineWidth: 1.5).opacity(selected ? 1 : 0) }
        }
        .buttonStyle(BarButton())
        .accessibilityLabel("Colore \(ink.name.lowercased())")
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
            .frame(minWidth: 26, maxWidth: 44, minHeight: 50)
            .contentShape(.rect)
    }
}

private extension Ink {
    var name: String {
        switch self {
        case .black: Look.now.paper.isDark ? "Bianco" : "Nero"
        case .red: "Rosso"
        case .blue: "Blu"
        case .green: "Verde"
        case .yellow: "Giallo"
        }
    }
}
