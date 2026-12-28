import SwiftUI

/// Which version the page shows or, apart, how it looks. The page behind changes at once.
struct TextPanel: View {
    let reader: Reader
    let styling: Bool
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) { if styling { style } else { versions } }
            .padding(.horizontal, 20)
            .padding(.top, styling ? 16 : 8)
            .padding(.bottom, styling ? 16 : 14)
    }

    @ViewBuilder private var style: some View {
        sizes
        heading("Carattere")
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: type.isAccessibilitySize ? 1 : 3), spacing: 8) {
            ForEach(Typeface.allCases, id: \.self, content: face)
        }
        heading("Interlinea")
        choice(Leading.allCases, reader.leading, \.name) { reader.leading = $0 }
        heading("Pagina")
        choice(Appearance.allCases, reader.appearance, \.name) { reader.appearance = $0 }
        HStack(spacing: 8) { ForEach(Paper.all(dark: reader.paper.isDark), id: \.self, content: swatch) }
            .padding(.top, 10)
        heading("Ingrandimento")
        zooms
    }

    @ViewBuilder private var versions: some View {
        ForEach(Version.allCases, id: \.self) { version in
            row(version)
            Divider()
        }
        Group {
            if reader.version == .libera {
                Text("Traduzione in revisione: mancano alcuni versetti, per esempio Luca 17:36 e Atti 8:37.")
            }
            if reader.version == .nta {
                Text("Revisione 26.11, CC BY-SA 4.0. NTA — Nuova Traduzione Aperta, derivata dalla Open Translation Bible, edizione italiana.")
            }
            if reader.version == .aperta {
                Text("CC BY-SA 4.0. Bibbia Aperta — Open Translation Bible, edizione italiana.")
            }
            Text("Tieni premuto Aa per cambiare l’aspetto della pagina.")
        }
        .font(.footnote)
        .foregroundStyle(Color(BookText.ink).opacity(0.75))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 10)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color(BookText.ink).opacity(0.7))
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 18)
            .padding(.bottom, 8)
    }

    private func face(_ face: Typeface) -> some View {
        let selected = reader.typeface == face
        return Button { reader.typeface = face } label: {
            Text(face.name)
                .font(.custom(face.roman, size: 16, relativeTo: .body))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Color(BookText.ink))
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(BookText.ink).opacity(0.06), in: .rect(cornerRadius: 12))
                .overlay { outline(selected) }
        }
        .buttonStyle(PressedRow())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func outline(_ selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: 12).strokeBorder(Color(BookText.accent), lineWidth: 2).opacity(selected ? 1 : 0)
    }

    private func choice<T: Hashable>(_ all: [T], _ current: T, _ name: KeyPath<T, String>, set: @escaping (T) -> Void) -> some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(all, id: \.self) { one in
                Button { set(one) } label: {
                    Text(one[keyPath: name])
                        .font(.subheadline.weight(one == current ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(one == current ? card : Color(BookText.ink))
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color(BookText.ink).opacity(one == current ? 0.85 : 0), in: .rect(cornerRadius: 12))
                        .contentShape(.rect)
                }
                .buttonStyle(PressedRow())
                .accessibilityAddTraits(one == current ? .isSelected : [])
            }
        }
        .background(Color(BookText.ink).opacity(0.06), in: .rect(cornerRadius: 12))
    }

    private func swatch(_ paper: Paper) -> some View {
        let selected = reader.paper == paper
        return Button { reader.paper = paper } label: {
            Text(paper.name)
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Color(paper.ink))
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color(paper.page), in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color(BookText.ink).opacity(0.25)) }
                .overlay { outline(selected) }
        }
        .buttonStyle(PressedRow())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var zooms: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                zoomStep(-1, "minus.magnifyingglass", "Riduci la pagina")
                Text(reader.zoom, format: .percent)
                    .font(.body.monospacedDigit())
                    .foregroundStyle(Color(BookText.ink))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Ingrandimento")
                    .accessibilityValue(Text(reader.zoom, format: .percent))
                zoomStep(1, "plus.magnifyingglass", "Ingrandisci la pagina")
            }
            if reader.zoom > 1 {
                Text("Due tocchi sulla pagina la riportano intera.")
                    .font(.footnote)
                    .foregroundStyle(Color(BookText.ink).opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func zoomStep(_ by: Int, _ symbol: String, _ name: String) -> some View {
        let next = (Reader.zooms.firstIndex(of: reader.zoom) ?? 0) + by, possible = Reader.zooms.indices.contains(next)
        return Button { reader.zoom = Reader.zooms[next] } label: {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(Color(BookText.ink))
                .frame(width: 72, height: 44)
                .background(Color(BookText.ink).opacity(0.06), in: .capsule)
        }
        .buttonStyle(PressedRow())
        .accessibilityLabel(name)
        .opacity(possible ? 1 : 0.35)
        .disabled(!possible)
    }

    private var level: Int { Reader.sizes.firstIndex(of: reader.size) ?? 2 }

    private var sizes: some View {
        HStack(spacing: 14) {
            step(-1, 15)
            HStack(spacing: 6) {
                ForEach(Reader.sizes.indices, id: \.self) { i in
                    Circle().fill(Color(BookText.ink).opacity(i <= level ? 0.8 : 0.32)).frame(width: 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel("Dimensione del testo")
            .accessibilityValue("\(level + 1) di \(Reader.sizes.count)")
            .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
            step(1, 25)
        }
    }

    private func step(_ by: Int, _ size: CGFloat) -> some View {
        let possible = Reader.sizes.indices.contains(level + by)
        return Button { change(by) } label: {
            Text("A")
                .font(.custom("IowanOldStyle-Roman", fixedSize: size))
                .foregroundStyle(Color(BookText.ink))
                .frame(width: 72, height: 44)
                .background(Color(BookText.ink).opacity(0.06), in: .capsule)
        }
        .buttonStyle(PressedRow())
        .accessibilityLabel(by < 0 ? "Testo più piccolo" : "Testo più grande")
        .opacity(possible ? 1 : 0.35)
        .disabled(!possible)
    }

    private func change(_ by: Int) {
        if Reader.sizes.indices.contains(level + by) { reader.size = Reader.sizes[level + by] }
    }

    private func row(_ version: Version) -> some View {
        Button { reader.version = version } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { title(version) }
                    VStack(alignment: .leading, spacing: 0) { title(version) }
                }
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

    @ViewBuilder private func title(_ version: Version) -> some View {
        Text(version.name)
            .font(.custom("IowanOldStyle-Roman", size: 19, relativeTo: .body))
            .foregroundStyle(Color(BookText.ink))
        Text(version.note.map { "\(version.year), \($0)" } ?? version.year)
            .font(.footnote)
            .foregroundStyle(Color(BookText.ink).opacity(0.7))
    }
}
