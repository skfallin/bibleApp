import Testing
import UIKit
@testable import Bibbia

nonisolated private let open = CGRect(x: 0, y: 0, width: 951, height: 669)
nonisolated private let closed = CGRect(x: 0, y: 0, width: 466, height: 669)
nonisolated private let metrics = PageMetrics(
    size: CGSize(width: 475.5, height: 669), spread: true, top: 54, bottom: 50, inner: 34, outer: 84)

struct BibleTests {
    @Test(arguments: Version.bundled) func everyBookIsComplete(_ version: Version) {
        let left = ["LUK 17036", "ACT 8037", "ACT 15034", "ACT 24007", "ROM 16025", "ESG 4006", "ESG 9005", "ESG 9030"]
        var missing: [String] = []
        for book in version.books {
            let chapters = BookText.verses(book, version)
            #expect(chapters.count == book.chapters, "\(book.name)")
            for (c, verses) in chapters.enumerated() {
                #expect(!verses.isEmpty)
                for (v, verse) in verses.enumerated() {
                    if verse.isEmpty { missing.append("\(book.code) \((c + 1) * 1000 + v + 1)") }
                    #expect(verse.range(of: #"\([HG]\d"#, options: .regularExpression) == nil)
                }
            }
        }
        #expect(version.books.count == (version == .libera ? 78 : 66))
        // Only the verses this edition itself leaves out.
        #expect(Set(missing.filter { !$0.hasPrefix("SIR") }) == (version == .libera ? Set(left) : []))
        #expect(missing.count == (version == .libera ? 44 : 0))
    }

    @Test func addedWordsAreInItalics() {
        let parts = BookText.words("la luce [era] buona. [E] vide", marksAddedWords: true)
        #expect(parts.map(\.text) == ["la luce ", "era", " buona. ", "E", " vide"])
        #expect(parts.map(\.added) == [false, true, false, true, false])
        #expect(BookText.words("[vero]", marksAddedWords: false).map(\.text) == ["[vero]"])
        #expect(!BookText.load(Book.old[0], .diodati).string.contains("["))
    }

    @Test func leftOutVersesHaveNoNumber() {
        let luke = BookText.load(Book.new[2], .libera).string
        #expect(luke.contains("35\u{202F}") && !luke.contains("36\u{202F}Due uomini"))
    }
}

struct PlaceTests {
    @Test func everyPageLeadsBackToItself() {
        let layout = BookLayout(text: BookText.load(john, .riveduta), title: "Giovanni", metrics: metrics)
        for page in 0..<layout.pageCount {
            let (verse, offset) = layout.verse(at: layout.firstCharacter(of: page))
            #expect(layout.page(containing: layout.character(of: verse, offset: offset)) == page)
        }
    }

    @Test func aVerseLeftOutLeadsToTheNextOne() {
        let layout = BookLayout(text: BookText.load(Book.new[2], .libera), title: "Luca", metrics: metrics)
        #expect(layout.verse(at: layout.character(of: 17036, offset: 40)).verse == 17037)
        #expect(layout.verse(at: layout.character(of: 99001, offset: 0)).verse == 24053)
        // A longer verse in another version.
        #expect(layout.verse(at: layout.character(of: 3016, offset: 9000)).verse == 3016)
    }

    @Test func remembersWhereItWas() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        #expect(Reader(defaults: defaults).place == Place(book: "JOH", verse: 1001))
        let reader = Reader(defaults: defaults)
        reader.version = .libera
        reader.size = 23
        reader.place = Place(book: "TOB", verse: 4003, offset: 12)
        let again = Reader(defaults: defaults)
        #expect(again.place == reader.place && again.version == .libera && again.size == 23)
        // The other versions do not have Tobit.
        again.version = .diodati
        #expect(again.place.book == "GEN")
        #expect(Reader(defaults: defaults).place.book == "GEN")
    }
}

struct WholeBibleTests {
    private func book(_ reader: Reader, _ frame: CGRect = open) -> BookView {
        let view = BookView(reader: reader, marks: scratchMarks(), pen: Pen(defaults: scratch()))
        view.frame = frame
        view.layoutIfNeeded()
        return view
    }

    private func follow(_ view: BookView, until done: () -> Bool) async throws {
        view.follow()
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(20)) }
        #expect(done())
    }

    @Test(arguments: [open, closed]) func turnsFromOneBookToTheNextAndBack(_ frame: CGRect) {
        // Jude is short: a few turns reach Revelation.
        let reader = reader("JUD"), view = book(reader, frame)
        for _ in 0..<12 where reader.place.book == "JUD" { #expect(view.accessibilityScroll(.next)) }
        #expect(reader.place == Place(book: "REV", verse: 0))
        #expect(view.accessibilityScroll(.previous))
        #expect(reader.place.book == "JUD")
    }

    @Test func theBibleHasTwoEnds() {
        let first = reader("GEN", 0), last = reader("REV", 22021)
        #expect(!book(first).accessibilityScroll(.previous))
        #expect(!book(last).accessibilityScroll(.next))
        #expect(first.place.book == "GEN" && last.place.book == "REV")
    }

    @Test func theVerseStaysWhenEverythingElseChanges() async throws {
        let reader = reader("JOH", 11035), view = book(reader)
        let place = reader.place, before = view.page
        view.frame = closed
        view.layoutIfNeeded()
        #expect(view.accessibilityLabel?.contains("Gesù pianse") == true)
        view.frame = open
        view.layoutIfNeeded()
        #expect(view.page == before)
        reader.size = 26
        try await follow(view) { view.page != before }
        #expect(view.accessibilityLabel?.contains("Gesù pianse") == true)
        reader.version = .diodati
        try await follow(view) { view.accessibilityLabel?.contains("E Gesù lagrimò") == true }
        #expect(reader.place == place)
    }

    @Test func opensTheChosenChapter() async throws {
        let reader = reader(), view = book(reader)
        reader.place = Place(book: "PSA", verse: 23001)
        try await follow(view) { view.accessibilityLabel?.contains("L’Eterno è il mio pastore") == true }
    }

    @Test func aChoiceTakenBackAtOnceChangesNothing() async throws {
        let reader = reader("JOH", 11035), view = book(reader)
        let before = view.page, size = reader.size
        reader.size = 26
        view.follow()
        reader.size = size
        view.follow()
        try await Task.sleep(for: .seconds(1))
        #expect(view.page == before)
    }
}

@Test func buttonsStartWhereTheClockColumnEnds() {
    let clock = CGRect(x: 867, y: 0, width: 84, height: 124)
    let withTwoActivities = CGRect(x: 867, y: 0, width: 84, height: 208)
    #expect(clockEnd([clock], in: open.size) == 124)
    #expect(clockEnd([withTwoActivities], in: open.size) == 208)
    // Covered areas away from the top of the right margin do not move them.
    let left = CGRect(x: 0, y: 0, width: 84, height: 124)
    let bottom = CGRect(x: 867, y: 600, width: 84, height: 69)
    #expect(clockEnd([left, bottom], in: open.size) == 0)
}

@MainActor @Test func textKeepsClearOfTheButtons() {
    // An iPhone 18 Pro on its side: the camera takes less than the buttons do.
    let phone = BookView.metrics(CGSize(width: 874, height: 402), safe: UIEdgeInsets(top: 0, left: 62, bottom: 20, right: 62))
    #expect(phone.spread && phone.outer == 78)
    let duo = BookView.metrics(open.size, safe: UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 84))
    #expect(duo.outer == 84)
    let upright = BookView.metrics(CGSize(width: 402, height: 874), safe: UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0))
    #expect(upright.outer == 26)
}

@Test func buttonsGoAroundACameraHalfwayDown() {
    #expect(buttonsFit(under: 0, in: 402))
    #expect(!buttonsFit(under: 264, in: 402))
    #expect(buttonsFit(under: 208, in: 669))
}

@MainActor     @Test func aHiddenVersionLeavesTheMenuButNotItsMarks() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let reader = Reader(defaults: defaults)
        reader.hidden = [.diodati, .libera]
        let again = Reader(defaults: defaults)
        #expect(again.hidden == [.diodati, .libera])
        #expect(!again.versions.contains(.diodati) && again.versions.contains(.nta))
        // Only this one has the book: the bookmark opens it, and the menu shows where one is.
        again.open(Stop(version: .libera, book: "TOB", verse: 1001))
        #expect(again.version == .libera && again.versions.contains(.libera))
        again.version = .riveduta
        #expect(!again.versions.contains(.libera))
    }
