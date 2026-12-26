import SwiftUI

extension Font {
    static func book(_ size: CGFloat, _ style: Font.TextStyle = .body) -> Font {
        .custom("IowanOldStyle-Roman", size: size, relativeTo: style)
    }
}

/// How often, how much and when. The same on the first run and in the profile.
struct GoalForm: View {
    let profile: Profile

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            choices("Ogni quanto", [1, 2, 3, 7].map { every in { $0.every = every } }) {
                $0.rhythm.prefix(1).uppercased() + $0.rhythm.dropFirst()
            }
            // One choice: an appointment is made of minutes or of chapters.
            choices("Quanto leggere", [5, 10, 20].map { minutes in { ($0.minutes, $0.chapters) = (minutes, nil) } }
                + [1, 2, 3].map { count in { $0.chapters = count } }) { $0.amount }
            DatePicker(selection: time, displayedComponents: .hourAndMinute) { Text("A che ora").font(.book(19)) }
                .environment(\.locale, Locale(identifier: "it_IT"))
                .tint(Color(BookText.accent))
        }
        .foregroundStyle(Color(BookText.ink))
    }

    private var goal: Goal {
        get { profile.person.habit.goal }
        nonmutating set { profile.person.habit.change(to: newValue, on: Day.of(.now)) }
    }

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: goal.hour, minute: goal.minute, second: 0, of: .now) ?? .now
        } set: {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
            goal.hour = parts.hour ?? goal.hour
            goal.minute = parts.minute ?? goal.minute
        }
    }

    /// Each choice is what it does to the goal, and it is selected when it would change nothing.
    private func choices(_ title: String, _ edits: [(inout Goal) -> Void], name: @escaping (Goal) -> String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.book(19)).accessibilityAddTraits(.isHeader)
            Flow(spacing: 8) {
                ForEach(edits.indices, id: \.self) { index in
                    let choice = { var goal = goal; edits[index](&goal); return goal }()
                    Button(name(choice)) { goal = choice }
                        .buttonStyle(Chip(selected: goal == choice))
                        .accessibilityAddTraits(goal == choice ? .isSelected : [])
                }
            }
        }
    }
}

struct Chip: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(selected ? card : Color(BookText.ink))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Color(BookText.ink).opacity(selected ? 1 : 0.07), in: .rect(cornerRadius: 22))
            .contentShape(.rect(cornerRadius: 22))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Side by side, then on the next line.
private struct Flow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(proposal.width ?? .infinity, subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            defer {
                x += size.width + spacing
                line = max(line, size.height)
            }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}

struct AvatarGrid: View {
    let profile: Profile
    @ScaledMetric(relativeTo: .body) private var side = 62

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: min(side, 110)), spacing: 6)], spacing: 6) {
            ForEach(Avatars.all, id: \.id) { face in
                let selected = profile.person.avatar == face.id
                Button { profile.person.avatar = face.id } label: {
                    Avatar(id: face.id)
                        .padding(5)
                        .background(Color(BookText.ink).opacity(selected ? 0.07 : 0), in: .rect(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color(BookText.accent), lineWidth: selected ? 2 : 0)
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(PressedRow())
                .accessibilityLabel(face.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
