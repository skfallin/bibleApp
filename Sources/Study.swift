import SwiftUI

/// The verse being studied and the word picked in it, in the original language.
/// The books of the original text are numbered like the Riveduta.
@Observable final class Study {
    enum Tab: String, CaseIterable {
        case compare = "Confronta", words = "Parole", elsewhere = "Altrove"
    }

    /// Words of the page to light, as one version counts them.
    struct Lit: Equatable {
        let version: Version
        let spots: Set<Spot>
    }

    var tab = Tab.compare { didSet { light() } }
    private(set) var isOpen = false
    /// The page is ready for its half of the screen. Until then the panel lies over the whole page.
    private(set) var isCut = false
    /// Just closed: for a moment the page still shows where the verse is, to read on from there.
    private(set) var isLingering = false
    private(set) var verse = Stop(version: .riveduta, book: "JOH", verse: 1001)
    /// Its position in the verse.
    private(set) var word: Int?
    /// The one a word tapped on the page stands for, lit without opening its card.
    private(set) var found: Int?
    /// A word tapped on the page that has no sure original.
    private(set) var missed: String?
    /// On the page, the word tapped and those that translate the original picked here.
    private(set) var lit: Lit?
    /// What was open before the study itself left the page: the place and the verse studied there.
    private(set) var origin: (place: Place, version: Version, verse: Stop)?
    private(set) var text: StudyText?
    private(set) var lexicon: Lexicon?
    /// Where the verse is on the page and its name in the panel, for the line that joins them.
    var spot: CGPoint?
    var title: CGFloat = 0
    /// A word to pick as soon as its book is read.
    @ObservationIgnored private var sought: Int?
    /// The words of a verse on the page and the one tapped, to find as soon as the book is read.
    @ObservationIgnored private var tapped: (words: [Substring], index: Int)?
    @ObservationIgnored private var touched: (version: Version, spot: Spot)?
    /// The version on the page.
    @ObservationIgnored private var reading = Version.riveduta
    @ObservationIgnored private var lingering: Task<Void, Never>?

    /// The verse to shade on the page.
    var shown: Stop? { isOpen || isLingering ? verse : nil }

    func open(_ stop: Stop) {
        dim()
        isOpen = true
        tab = .compare
        pick(nil)
        study(stop.verse, of: stop.book, in: stop.version)
    }

    func cut() { isCut = isOpen }

    func close(lingering time: Duration = .milliseconds(2800)) {
        guard isOpen else { return }
        isOpen = false
        isCut = false
        spot = nil
        origin = nil
        light()
        // The page takes half a second to get the whole screen back: the verse stays in sight for two more.
        isLingering = true
        lingering = Task {
            try? await Task.sleep(for: time)
            if !Task.isCancelled { isLingering = false }
        }
    }

    /// Closes and leaves the book open where it was, wherever the study went in the meantime.
    func finish(_ reader: Reader) {
        let wasAway = origin != nil
        goBack(reader)
        close()
        if wasAway { dim() }
    }

    /// To the page the study left, and its verse.
    func goBack(_ reader: Reader) {
        guard let origin else { return }
        let start = Stop(version: origin.version, book: origin.place.book, verse: origin.place.verse)
        if reader.version == origin.version { reader.place = origin.place }
        else if let here = start.verse(in: reader.version) { reader.place = Place(book: start.book, verse: here) }
        verse = origin.verse
        pick(nil)
        self.origin = nil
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
        // The reader turned the pages: there is nothing to go back to.
        origin = nil
        // A page may begin in the middle of a verse, or with the title of the book.
        let carried = place.verse == 0 || place.offset > 0 && visible.lowerBound > place.verse
        study(max(carried ? visible.lowerBound : place.verse, 1001), of: place.book, in: reader.version)
    }

    /// The number is the one the version gives it.
    func study(_ number: Int, of book: String, in version: Version) {
        reading = version
        let home = Numbering.verse(number, book: book, from: version, to: .riveduta) ?? number
        guard verse.book != book || verse.verse != home else { return }
        verse.book = book
        verse.verse = home
        pick(nil)
    }

    /// A word on the page: its verse, and in it the word it translates.
    func study(_ spot: Spot, of book: Book, in version: Version) {
        let before = verse
        study(spot.verse, of: book.code, in: version)
        if verse == before, Self.hasText(book.code) { tab = .words }
        pick(nil)
        let words = BookText.tokens(of: spot.verse, in: BookText.verses(book, version), version)
        guard words.indices.contains(spot.word) else { return }
        tapped = (words, spot.word)
        touched = (version, spot)
        seek()
    }

    func pick(_ word: Int?) {
        self.word = word
        (found, missed, sought, tapped, touched) = (nil, nil, nil, nil, nil)
        light()
    }

    /// Lights on the page what is picked here, in the version now open.
    func light(in version: Version? = nil) {
        if let version { reading = version }
        var spots: Set<Spot> = []
        if let touched, touched.version == reading { spots.insert(touched.spot) }
        if let target = word ?? found, let text = text(verse.book), let lexicon,
           let here = verse.verse(in: reading), let book = reading.books.first(where: { $0.code == verse.book }) {
            let tokens = BookText.tokens(of: here, in: BookText.verses(book, reading), reading), lemmas = words.map { text.lemma[$0] }
            for i in tokens.indices where lexicon.links.original(of: i, in: tokens, among: lemmas) == target { spots.insert(Spot(verse: here, word: i)) }
        }
        let new = isOpen && tab == .words && !spots.isEmpty ? Lit(version: reading, spots: spots) : nil
        if lit != new { lit = new }
    }

    /// To another verse with the same word.
    func open(_ use: Use, lemma: Int? = nil, reader: Reader) {
        let left = verse
        verse.book = use.book
        verse.verse = use.verse
        pick(nil)
        sought = lemma
        seek()
        turn(reader, from: left)
    }

    func step(_ distance: Int, reader: Reader) {
        guard let next = text(verse.book)?.verse(distance, from: verse.verse) else { return }
        let left = verse
        verse.verse = next
        pick(nil)
        turn(reader, from: left)
    }

    func canStep(_ distance: Int) -> Bool { text(verse.book)?.verse(distance, from: verse.verse) != nil }

    /// Brings the verse in sight.
    private func turn(_ reader: Reader, from left: Stop) {
        guard let here = verse.verse(in: reader.version) else { return }
        guard reader.place.book != verse.book || reader.visible?.contains(here) != true else { return }
        if origin == nil { origin = (reader.place, reader.version, left) }
        reader.place = Place(book: verse.book, verse: here)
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
        guard let text = text(verse.book), let lexicon else { return }
        if let sought {
            word = words.firstIndex { text.lemma[$0] == sought }
            self.sought = nil
        }
        if let tapped, !words.isEmpty {
            found = lexicon.links.original(of: tapped.index, in: tapped.words, among: words.map { text.lemma[$0] })
            missed = found == nil ? tapped.words[tapped.index].trimmingCharacters(in: .punctuationCharacters) : nil
        }
        tapped = nil
        light()
    }
}

/// A verse as one version has it, with the words that the one being read does not have.
nonisolated struct Reading: Identifiable, Sendable {
    let version: Version
    /// Nil when the version leaves the verse out.
    let number: Int?
    let words: [(text: String, isNew: Bool)]
    var id: Version { version }

    /// Articles and prepositions change with every sentence and say nothing of what it means.
    private static let small = Set(Links.stems("""
        il lo la i gli le l un uno una di a ad da in con su per tra fra e ed o od d che del dello della dei degli delle dell al allo alla \
        ai agli alle all dal dallo dalla dai dagli dalle dall nel nello nella nei negli nelle nell sul sullo sulla sui sugli sulle sull \
        si ci vi ne mi ti s c v
        """))

    /// The version open on the page comes first.
    @concurrent static func all(of stop: Stop, in versions: [Version], reading: Version) async -> [Reading] {
        var known: Set<String> = []
        return ([reading] + versions.filter { $0 != reading }).compactMap { version in
            guard !Task.isCancelled, let book = version.books.first(where: { $0.code == stop.book }) else { return nil }
            let here = stop.verse(in: version)
            let words = here.map { BookText.tokens(of: $0, in: BookText.verses(book, version), version) } ?? []
            if version == reading { known = Set(words.flatMap(Links.stems)) }
            return Reading(version: version, number: words.isEmpty ? nil : here, words: words.map { word in
                // Of «dell’uomo» the last part counts.
                let stem = Links.stems(word).last
                return (String(word), !known.isEmpty && stem.map { !known.contains($0) && !small.contains($0) } ?? false)
            })
        }
    }
}

/// A passage on the theme of a verse.
nonisolated struct Passages: Sendable {
    /// More than this is a chapter to read, not a passage to glance at.
    private static let most = 3

    /// Made by `tools/altrove.py`. The most fitting first.
    @concurrent static func about(_ verse: Stop, in version: Version) async -> [Use] {
        guard Lexicon.books.contains(verse.book) else { return [] }
        let book: [[[Int]]] = StudyText.read("\(verse.book)-altrove"), chapter = verse.verse / 1000 - 1, number = verse.verse % 1000 - 1
        guard book.indices.contains(chapter), book[chapter].indices.contains(number) else { return [] }
        let list = book[chapter][number], pairs = stride(from: 0, to: list.count - 1, by: 2).map { (start: list[$0], more: list[$0 + 1]) }
        // In the order of the Bible each book is read once.
        let ids = Set(pairs.flatMap { $0.start...$0.start + min($0.more, most - 1) }).sorted()
        let uses = Dictionary(uniqueKeysWithValues: await Use.all(ids, in: version).map { ($0.id, $0) })
        return pairs.compactMap { start, more in
            guard let first = uses[start] else { return nil }
            let text = (start...start + min(more, most - 1)).compactMap { uses[$0]?.text }.joined(separator: " ")
            let last = Numbering.verse((start + more) % 1_000_000, book: first.book, from: .riveduta, to: version).map { $0 % 1000 }
            return Use(id: start, book: first.book, verse: first.verse, name: more > 0 ? "\(first.name)-\(last ?? 0)" : first.name,
                       text: more >= most ? text + " …" : text)
        }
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
    private(set) var links = Links(links: [], none: [:])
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
        lexicon.links = StudyText.read(greek ? "greek-links" : "hebrew-links")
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

/// Which Italian words translate each word of a lexicon, learnt from the bundled versions by `tools/allinea.py`,
/// which cuts the words and weighs their places in the same way.
nonisolated struct Links: Decodable, Sendable {
    /// For each word of the lexicon the Italian stems, in millionths.
    let links: [[String: Int]]
    /// The stems that translate nothing.
    let none: [String: Int]

    private static let letters = Set("abcdefghijklmnopqrstuvwxyzàèéìíòóùú")
    private static let accents: [Character: Character] = ["é": "è", "í": "ì", "ó": "ò", "ú": "ù"]

    static func stems(_ text: Substring) -> [String] {
        text.lowercased().split { !letters.contains($0) }.map { word in
            String(word.map { accents[$0] ?? $0 }.prefix(word.count == 5 ? 4 : 5))
        }
    }

    /// The position in the original of what a word of the verse translates, if it is clearly likelier than all the rest together.
    func original(of word: Int, in words: [Substring], among lemmas: [Int]) -> Int? {
        let stems = words.map(Self.stems)
        // Of «dell’uomo» the last part counts.
        guard let stem = stems[word].last else { return nil }
        let place = (Double(stems[...word].joined().count) - 0.5) / Double(stems.joined().count)
        let near = lemmas.indices.map { exp(-8 * abs(place - (Double($0) + 0.5) / Double(lemmas.count))) }
        let whole = near.reduce(0, +)
        let scores = zip(near, lemmas).map { 0.92 * $0 / whole * Double(links[$1][stem] ?? 0) }
        guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }) else { return nil }
        return scores[best] > 0.6 * (scores.reduce(0, +) + 0.08 * Double(none[stem] ?? 0)) ? best : nil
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
