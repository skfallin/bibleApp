import SwiftUI

/// The verse being studied and the word picked in it, in the original language.
/// The books of the original text are numbered like the Riveduta.
@Observable final class Study {
    private(set) var isOpen = false
    /// The page is ready for its half of the screen. Until then the panel lies over the whole page.
    private(set) var isCut = false
    /// Just closed: for a few seconds the page still shows where the verse is, to read on from there.
    private(set) var isLingering = false
    private(set) var verse = Stop(version: .riveduta, book: "JOH", verse: 1001)
    /// Its position in the verse.
    private(set) var word: Int?
    private(set) var text: StudyText?
    private(set) var lexicon: Lexicon?
    /// Where the verse is on the page and its name in the panel, for the line that joins them.
    var spot: CGPoint?
    var title: CGFloat = 0
    /// A word to pick as soon as its book is read.
    @ObservationIgnored private var sought: Int?
    @ObservationIgnored private var lingering: Task<Void, Never>?

    /// The verse to shade on the page.
    var shown: Stop? { isOpen || isLingering ? verse : nil }

    func open(_ stop: Stop) {
        dim()
        isOpen = true
        study(stop.verse, of: stop.book, in: stop.version)
    }

    func cut() { isCut = isOpen }

    func close(lingering time: Duration = .seconds(4)) {
        guard isOpen else { return }
        isOpen = false
        isCut = false
        spot = nil
        isLingering = true
        lingering = Task {
            try? await Task.sleep(for: time)
            if !Task.isCancelled { isLingering = false }
        }
    }

    private func dim() {
        lingering?.cancel()
        isLingering = false
    }

    /// Goes with the pages when they leave the verse behind. After a choice in the index it goes there in any case.
    func follow(_ reader: Reader, asked: Bool = false) {
        guard shown != nil else { return }
        let place = reader.place, visible = reader.visible ?? place.verse...place.verse
        if !asked, verse.book == place.book, let here = verse.verse(in: reader.version), here == place.verse || visible.contains(here) { return }
        guard isOpen else { return dim() }
        // A page may begin in the middle of a verse, or with the title of the book.
        let carried = place.verse == 0 || place.offset > 0 && visible.lowerBound > place.verse
        study(max(carried ? visible.lowerBound : place.verse, 1001), of: place.book, in: reader.version)
    }

    /// The number is the one the version gives it.
    func study(_ number: Int, of book: String, in version: Version) {
        let home = Numbering.verse(number, book: book, from: version, to: .riveduta) ?? number
        guard verse.book != book || verse.verse != home else { return }
        verse.book = book
        verse.verse = home
        word = nil
        sought = nil
    }

    func pick(_ word: Int?) { self.word = word }

    /// To another verse with the same word.
    func open(_ use: Use, lemma: Int, reader: Reader) {
        verse.book = use.book
        verse.verse = use.verse
        word = nil
        sought = lemma
        seek()
        turn(reader)
    }

    func step(_ distance: Int, reader: Reader) {
        guard let next = text(verse.book)?.verse(distance, from: verse.verse) else { return }
        verse.verse = next
        word = nil
        turn(reader)
    }

    func canStep(_ distance: Int) -> Bool { text(verse.book)?.verse(distance, from: verse.verse) != nil }

    /// Brings the verse in sight.
    private func turn(_ reader: Reader) {
        guard let here = verse.verse(in: reader.version) else { return }
        if reader.place.book != verse.book || reader.visible?.contains(here) != true { reader.place = Place(book: verse.book, verse: here) }
    }

    /// The forms of the verse in the order of the original.
    var words: [Int] { text(verse.book)?.words(of: verse.verse) ?? [] }
    var isLoaded: Bool { text?.code == verse.book }
    static func hasText(_ book: String) -> Bool { Lexicon.books.contains(book) }

    private func text(_ book: String) -> StudyText? { text?.code == book ? text : nil }

    func load() async {
        let code = verse.book
        guard Self.hasText(code), text?.code != code || lexicon == nil else { return }
        let isGreek = StudyText.isGreek(code)
        async let newText = StudyText.load(code)
        let newLexicon = if let lexicon, lexicon.isGreek == isGreek { lexicon } else { await Lexicon.load(greek: isGreek) }
        let loaded = await newText
        guard !Task.isCancelled else { return }
        (text, lexicon) = (loaded, newLexicon)
        seek()
    }

    private func seek() {
        guard let sought, let text = text(verse.book) else { return }
        word = words.firstIndex { text.lemma[$0] == sought }
        self.sought = nil
    }
}

/// A book in the original language. The arrays run side by side, one entry for each different form.
nonisolated struct StudyText: Decodable, Sendable {
    private enum CodingKeys: CodingKey { case text, translit, lemma, note, gloss, notes, verses }

    private(set) var code = ""
    let text: [String]
    let translit: [String]
    /// In the lexicon.
    let lemma: [Int]
    /// In `notes`.
    let note: [Int]
    let gloss: [String]
    let notes: [String]
    /// Chapters of verses of forms.
    let verses: [[[Int]]]

    static func isGreek(_ code: String) -> Bool { Book.new.contains { $0.code == code } }

    @concurrent static func load(_ code: String) async -> StudyText {
        var text: StudyText = read(code)
        text.code = code
        return text
    }

    /// Bundled with the app: a missing file is a build error, not a runtime condition.
    static func read<T: Decodable>(_ name: String) -> T {
        try! JSONDecoder().decode(T.self, from: Data(contentsOf: Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Study")!))
    }

    func words(of verse: Int) -> [Int] {
        let chapter = verse / 1000 - 1, number = verse % 1000 - 1
        guard verses.indices.contains(chapter), verses[chapter].indices.contains(number) else { return [] }
        return verses[chapter][number]
    }

    /// The verse before or after, across chapters.
    func verse(_ distance: Int, from verse: Int) -> Int? {
        let chapter = verse / 1000, number = verse % 1000 + distance
        guard verses.indices.contains(chapter - 1) else { return nil }
        if number < 1 { return chapter > 1 ? (chapter - 1) * 1000 + verses[chapter - 2].count : nil }
        if number > verses[chapter - 1].count { return chapter < verses.count ? (chapter + 1) * 1000 + 1 : nil }
        return chapter * 1000 + number
    }
}

/// The words of one language, as a dictionary lists them.
nonisolated struct Lexicon: Decodable, Sendable {
    private enum CodingKeys: CodingKey { case lemma, translit, strong, kind, senses, books, verses }

    private(set) var isGreek = false
    let lemma: [String]
    let translit: [String]
    let strong: [String]
    let kind: [String]
    let senses: [[String]]
    /// Book, count, book, count...
    let books: [[Int]]
    /// Book * 1000000 + verse. The words found everywhere have only a few for each book.
    let verses: [[Int]]

    static let books = (Book.old + Book.new).map(\.code)

    @concurrent static func load(greek: Bool) async -> Lexicon {
        var lexicon: Lexicon = StudyText.read(greek ? "greek" : "hebrew")
        lexicon.isGreek = greek
        return lexicon
    }

    /// How many times the word is found in each book of its Testament.
    func counts(_ word: Int) -> [(book: Book, count: Int)] {
        let list = books[word]
        let found = Dictionary(uniqueKeysWithValues: stride(from: 0, to: list.count - 1, by: 2).map { (list[$0], list[$0 + 1]) })
        return isGreek
            ? Book.new.enumerated().map { ($1, found[$0 + Book.old.count] ?? 0) }
            : Book.old.enumerated().map { ($1, found[$0] ?? 0) }
    }
}

/// A verse where a word is found, in the version being read.
nonisolated struct Use: Identifiable, Equatable, Sendable {
    let id: Int
    let book: String
    let verse: Int
    let name: String
    let text: String

    @concurrent static func all(_ ids: [Int], in version: Version) async -> [Use] {
        var book: Book?, verses: [[String]] = [], uses: [Use] = []
        for id in ids {
            let code = Lexicon.books[id / 1_000_000], verse = id % 1_000_000
            if book?.code != code {
                guard !Task.isCancelled else { return [] }
                book = version.books.first { $0.code == code }
                verses = book.map { BookText.verses($0, version) } ?? []
            }
            guard let book, let here = Numbering.verse(verse, book: code, from: .riveduta, to: version),
                  verses.indices.contains(here / 1000 - 1), verses[here / 1000 - 1].indices.contains(here % 1000 - 1) else { continue }
            let text = BookText.words(verses[here / 1000 - 1][here % 1000 - 1], marksAddedWords: version == .diodati).map(\.text).joined()
            guard !text.isEmpty else { continue }
            uses.append(Use(id: id, book: code, verse: verse, name: "\(book.singular) \(here / 1000):\(here % 1000)", text: text))
        }
        return uses
    }
}
