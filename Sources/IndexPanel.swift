import SwiftUI

/// Pick a book, then a chapter.
struct IndexPanel: View {
    let reader: Reader
    let profile: Profile
    let pen: Pen
    let close: () -> Void
    @State private var part: Part
    @State private var opened: Book?
    @State private var showsProfile = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(reader: Reader, profile: Profile, pen: Pen, close: @escaping () -> Void) {
        self.reader = reader
        self.profile = profile
        self.pen = pen
        self.close = close
        let part = reader.version.parts.first { reader.version.books(in: $0).contains { $0.code == reader.place.book } } ?? .old
        _part = State(initialValue: part)
        _opened = State(initialValue: reader.version.books(in: part).first { $0.code == reader.place.book && $0.chapters > 1 })
    }

    var body: some View {
        // The index stays where it was, for when the profile closes.
        ZStack {
            index.opacity(showsProfile ? 0 : 1).accessibilityHidden(showsProfile)
            if showsProfile {
                ProfilePanel(reader: reader, profile: profile, pen: pen) { place in
                    reader.place = place
                    close()
                } back: { show(false) }
                    .transition(.opacity)
            }
        }
        // A Bible that comes in or goes away in the profile may not have the added books.
        .onChange(of: reader.version) { if !reader.version.parts.contains(part) { part = .old } }
    }

    private func show(_ profile: Bool) {
        withAnimation(.easeOut(duration: 0.2)) { showsProfile = profile } completion: {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    private var index: some View {
        VStack(spacing: 0) {
            Button { show(true) } label: { ProfileRow(profile: profile) }
                .buttonStyle(PressedRow())
                .accessibilityElement(children: .combine)
                .accessibilityHint("Apre il profilo")
                .padding(.horizontal, 20)
                .padding(.top, 14)
            Picker("Parte della Bibbia", selection: $part) {
                ForEach(reader.version.parts, id: \.self) { Text($0.short).accessibilityLabel($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(16)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(reader.version.books(in: part), id: \.self) { book in row(book, scroll) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }
                .onAppear { showPlace(scroll) }
                // Another part starts from its first book.
                .id(part)
            }
        }
    }

    private static let chapters = "chapters"
    private var currentChapter: Int { max(1, reader.place.verse / 1000) }

    /// The chapter of this book where the reading stopped, as the open version counts it.
    private func stopChapter(_ book: Book) -> Int? {
        guard let stop = reader.stop, stop.book == book.code else { return nil }
        return stop.verse(in: reader.version).map { max(1, $0 / 1000) }
    }

    private func showPlace(_ scroll: ScrollViewProxy) {
        guard let book = reader.version.books(in: part).first(where: { $0.code == reader.place.book }) else { return }
        scroll.scrollTo(book, anchor: .top)
        // Deep in a long book the chapter would be below the card. The same share of grid and card meet, so it lands in view.
        if opened == book, currentChapter > 30 {
            Task { scroll.scrollTo(Self.chapters, anchor: UnitPoint(x: 0, y: Double(currentChapter) / Double(book.chapters))) }
        }
    }

    @ViewBuilder private func row(_ book: Book, _ scroll: ScrollViewProxy) -> some View {
        let current = book.code == reader.place.book
        let stopped = stopChapter(book) != nil
        Button {
            if book.chapters == 1 { return open(book, 1) }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) {
                opened = opened == book ? nil : book
                // A long list closing above would carry this one out of sight.
                if opened == book { scroll.scrollTo(book, anchor: .top) }
            }
        } label: {
            HStack {
                Text(book.name)
                    .font(.custom("IowanOldStyle-Roman", size: 19, relativeTo: .body))
                    .foregroundStyle(Color(current ? BookText.accent : BookText.ink))
                if stopped {
                    Image(systemName: "bookmark.fill").font(.footnote).foregroundStyle(Color(BookText.accent))
                }
                Spacer()
                if book.chapters > 1 {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(BookText.ink).opacity(0.55))
                        .rotationEffect(.degrees(opened == book ? 180 : 0))
                }
            }
            .frame(minHeight: 46)
            .contentShape(.rect)
        }
        .buttonStyle(PressedRow())
        .accessibilityValue([current ? "Libro aperto" : nil, stopped ? "Segno di lettura" : nil].compactMap(\.self).joined(separator: ", "))
        .accessibilityHint(book.chapters == 1 ? "Apre il libro" : opened == book ? "Nasconde i capitoli" : "Mostra i capitoli")
        if opened == book {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 4)], spacing: 4) {
                ForEach(1...book.chapters, id: \.self) { chapter(book, $0) }
            }
            .id(Self.chapters)
            .padding(.bottom, 12)
            .transition(.opacity)
        }
    }

    private func chapter(_ book: Book, _ number: Int) -> some View {
        let current = book.code == reader.place.book && number == currentChapter
        let stopped = number == stopChapter(book)
        return Button { open(book, number) } label: {
            Text("\(number)")
                .font(.custom("IowanOldStyle-Roman", size: 17, relativeTo: .body))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(current ? card : Color(BookText.ink))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(current ? BookText.accent : BookText.ink).opacity(current ? 1 : 0.06), in: .rect(cornerRadius: 12))
                .overlay {
                    if stopped, !current { RoundedRectangle(cornerRadius: 12).strokeBorder(Color(BookText.accent), lineWidth: 1.5) }
                }
                .overlay(alignment: .topTrailing) {
                    if stopped {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(current ? card : Color(BookText.accent))
                            .padding(5)
                    }
                }
        }
        .buttonStyle(PressedRow())
        .accessibilityLabel("\(book.singular) \(number)")
        .accessibilityValue(stopped ? "Segno di lettura" : "")
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func open(_ book: Book, _ chapter: Int) {
        if let stop = reader.stop, chapter == stopChapter(book) {
            reader.open(stop)
        } else {
            reader.place = Place(book: book.code, verse: chapter * 1000 + 1)
        }
        close()
    }
}

struct PressedRow: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.5 : 1)
    }
}
