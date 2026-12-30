import Foundation
import Testing
@testable import Bibbia

/// The text itself is under copyright and not here: another Bible stands in for it.
struct OwnBibleTests {
    private struct File: Encodable {
        var version = "nr"
        var books: [String: [[String]]]
    }
    private let place = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var root: URL { place.appending(path: "Bible") }
    private let mark = Book.new[1]

    private func file(_ change: (inout File) -> Void = { _ in }) throws -> URL {
        var whole = File(books: Dictionary(uniqueKeysWithValues: Version.nuova.books.map { ($0.code, BookText.verses($0, .nta)) }))
        change(&whole)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let url = place.appending(path: "Bibbia.json")
        try JSONEncoder().encode(whole).write(to: url)
        return url
    }

    @Test func aWholeBibleComesIn() throws {
        #expect(try OwnBible.bring(file(), to: root) == .nuova)
        for book in Version.nuova.books { #expect(OwnBible.verses(book, .nuova, in: root) == BookText.verses(book, .nta)) }
        #expect(try OwnBible.folder(.nuova, in: root).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        // Again, over the one before, with nothing left behind.
        _ = try OwnBible.bring(file { $0.books["MAR"]![0][0] = "Altro" }, to: root)
        #expect(OwnBible.verses(mark, .nuova, in: root)[0][0] == "Altro")
        // Another one, beside it.
        #expect(try OwnBible.bring(file { $0.version = "r20" }, to: root) == .riveduta2020)
        #expect(OwnBible.verses(mark, .riveduta2020, in: root) == BookText.verses(mark, .nta))
        #expect(OwnBible.verses(mark, .nuova, in: root)[0][0] == "Altro")
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: root.path)) == ["nr", "r20"])
    }

    @Test func anythingElseStaysOutAndTouchesNothing() throws {
        _ = try OwnBible.bring(file(), to: root)
        let wrong: [(inout File) -> Void] = [
            { $0.version = "riv" }, { $0.books["REV"] = nil }, { $0.books["MAR"]!.removeLast() }, { $0.books["MAR"]![3] = [] },
            { $0.books["MAR"]![3][2] = " " }, { $0.books["MAR"]![3] = Array(repeating: "a", count: 1000) },
        ]
        for change in wrong { #expect(throws: (any Error).self) { try OwnBible.bring(file(change), to: root) } }
        let other = place.appending(path: "Altro.json")
        try Data("%PDF-1.5".utf8).write(to: other)
        #expect(throws: (any Error).self) { try OwnBible.bring(other, to: root) }
        #expect(OwnBible.verses(mark, .nuova, in: root) == BookText.verses(mark, .nta))
    }

    @Test func theCatholicBibleComesInWithItsOwnBooks() throws {
        var bible = File(version: "cei", books: [:])
        for book in Version.cei.books {
            bible.books[book.code] = Array(repeating: ["Uno", "", "Tre"], count: book.chapters)
        }
        #expect(Version.cei.books.count == 74)
        #expect(Version.cei.books.first { $0.code == "DAN" }?.chapters == 14)
        #expect(try OwnBible.bring(file { $0 = bible }, to: root) == .cei)
        #expect(OwnBible.verses(Version.cei.books.first { $0.code == "JOE" }!, .cei, in: root).count == 4)
        bible.books["MAR"]![0] = ["", " "]
        #expect(throws: (any Error).self) { try OwnBible.bring(file { $0 = bible }, to: root) }
    }

    @Test func withoutTheFileTheAppGoesOn() {
        #expect(OwnBible.verses(mark, .nuova, in: root).count == 16)
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set("nr", forKey: "version")
        #expect(Reader(defaults: defaults).version == (Version.nuova.isAvailable ? .nuova : .riveduta))
        let made = Mark(version: .nuova, book: "MAR", start: Spot(verse: 9051, word: 3), end: Spot(verse: 9051, word: 4), shape: .circle, ink: .red)
        #expect(made.inTheRiveduta.start.verse == 9050 && made.inTheRiveduta.shape == .underline)
        #expect(!Passage(Entry([made]), width: 300, size: 18).text.isEmpty)
    }
}
