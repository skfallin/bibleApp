import SwiftUI

/// Text size and version. The page behind changes at once.
struct TextPanel: View {
    let reader: Reader

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            sizes.padding(.bottom, 12)
            ForEach(Version.allCases, id: \.self) { version in
                Divider()
                row(version)
            }
            if reader.version == .libera {
                Text("Traduzione ancora in revisione. Lascia fuori alcuni versetti, per esempio Luca 17:36 e Atti 8:37.")
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    private var level: Int { Reader.sizes.firstIndex(of: reader.size) ?? 2 }

    private var sizes: some View {
        HStack(spacing: 14) {
            step(-1, 15)
            HStack(spacing: 6) {
                ForEach(Reader.sizes.indices, id: \.self) { i in
                    Circle().fill(Color(BookText.ink).opacity(i <= level ? 0.8 : 0.18)).frame(width: 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            step(1, 25)
        }
        .accessibilityElement()
        .accessibilityLabel("Dimensione del testo")
        .accessibilityValue("\(level + 1) di \(Reader.sizes.count)")
        .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
    }

    private func step(_ by: Int, _ size: CGFloat) -> some View {
        Button { change(by) } label: {
            Text("A")
                .font(.custom("IowanOldStyle-Roman", fixedSize: size))
                .foregroundStyle(Color(BookText.ink))
                .frame(width: 72, height: 44)
                .background(Color(BookText.ink).opacity(0.06), in: .capsule)
        }
        .buttonStyle(PressedRow())
        .disabled(!Reader.sizes.indices.contains(level + by))
    }

    private func change(_ by: Int) {
        if Reader.sizes.indices.contains(level + by) { reader.size = Reader.sizes[level + by] }
    }

    private func row(_ version: Version) -> some View {
        Button { reader.version = version } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(version.name)
                    .font(.custom("IowanOldStyle-Roman", size: 19, relativeTo: .body))
                    .foregroundStyle(Color(BookText.ink))
                Text(version == .libera ? "\(version.year), bozza" : version.year)
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.7))
                Spacer()
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color(BookText.accent))
                    .opacity(reader.version == version ? 1 : 0)
            }
            .frame(minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(PressedRow())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(reader.version == version ? .isSelected : [])
    }
}
