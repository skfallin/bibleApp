import SwiftUI

/// What each version is, which ones the Aa menu shows, and the reader's own ones coming in and going away.
struct VersionsPanel: View {
    let reader: Reader
    let back: () -> Void
    @State private var isChoosing = false
    @State private var hasFailed = false
    @State private var isRemoving = false
    @State private var leaving: Version?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: back) {
                Label("Profilo", systemImage: "chevron.left").font(.body.weight(.medium)).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(PressedRow())
            .padding(.horizontal, 20)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Versioni della Bibbia").font(.book(24, .title2)).accessibilityAddTraits(.isHeader)
                        small("Quelle spente non compaiono nel menu Aa. Segni e note restano, e puoi riaccenderle quando vuoi.")
                    }
                    ForEach(Version.allCases.filter(\.isAvailable), id: \.self, content: row)
                    #if !STORE
                    importing
                    #endif
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .foregroundStyle(Color(BookText.ink))
        .accessibilityAction(.escape, back)
        #if !STORE
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.json]) { result in
            do {
                let version = try OwnBible.bring(result.get())
                reader.hidden.remove(version)
                reader.version = version
            } catch {
                NSLog("Bible not brought in: %@", "\(error)")
                hasFailed = true
            }
        }
        .alert("Bibbia non importata", isPresented: $hasFailed) {} message: {
            Text("Il file è incompleto o non è una Bibbia che l’app sa leggere.")
        }
        .confirmationDialog("Togliere la \(leaving?.name ?? "") da questo iPhone?", isPresented: $isRemoving, titleVisibility: .visible, presenting: leaving) { gone in
            Button("Togli", role: .destructive) {
                // First the page, which may still read from it.
                if reader.version == gone { reader.version = reader.versions.first { $0 != gone } ?? .riveduta }
                try? FileManager.default.removeItem(at: OwnBible.folder(gone))
                leaving = nil
            }
        } message: { _ in
            Text("I tuoi segni restano. Per rileggerla dovrai importare di nuovo il file.")
        }
        #endif
    }

    private func row(_ version: Version) -> some View {
        let isShown = !reader.hidden.contains(version), isOpen = reader.version == version
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding { isShown } set: { if $0 { reader.hidden.remove(version) } else { reader.hidden.insert(version) } }) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(version.name).font(.book(19))
                    if !version.details.isEmpty { small(version.details) }
                }
            }
            .tint(Color(BookText.accent))
            // There is always one to read.
            .disabled(isOpen && isShown)
            small(version.about)
            if version.isOwn { small("Il testo è solo su questo iPhone: non va su iCloud né nei backup.") }
            if isOpen, isShown { small("La stai leggendo. Per nasconderla, aprine prima un’altra.") }
            if version.isOwn {
                Button("Togli da questo iPhone") {
                    leaving = version
                    isRemoving = true
                }
                .buttonStyle(Chip(selected: false))
                .accessibilityLabel("Togli la \(version.name) da questo iPhone")
            }
        }
    }

    #if !STORE
    private var importing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Aggiungi una tua Bibbia").font(.book(19)).accessibilityAddTraits(.isHeader)
            small("Per la Nuova Riveduta, la Riveduta 2020 e la CEI 2008, che sono protette da copyright. Serve il file già preparato sul Mac: un PDF così com’è non si può leggere.")
            Button("Importa una Bibbia") { isChoosing = true }.buttonStyle(Chip(selected: false))
        }
    }
    #endif

    private func small(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color(BookText.ink).opacity(0.75))
            .fixedSize(horizontal: false, vertical: true)
    }
}
