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
    private var folder: URL { place.appending(path: "Bible/nr") }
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
        try OwnBible.bring(file(), to: folder)
        for book in Version.nuova.books { #expect(OwnBible.verses(book, in: folder) == BookText.verses(book, .nta)) }
        #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        // Again, over the one before, with nothing left behind.
        try OwnBible.bring(file { $0.books["MAR"]![0][0] = "Altro" }, to: folder)
        #expect(OwnBible.verses(mark, in: folder)[0][0] == "Altro")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.deletingLastPathComponent().path) == ["nr"])
    }

    @Test func anythingElseStaysOutAndTouchesNothing() throws {
        try OwnBible.bring(file(), to: folder)
        let wrong: [(inout File) -> Void] = [
            { $0.version = "riv" }, { $0.books["REV"] = nil }, { $0.books["MAR"]!.removeLast() }, { $0.books["MAR"]![3] = [] },
            { $0.books["MAR"]![3][2] = " " }, { $0.books["MAR"]![3] = Array(repeating: "a", count: 1000) },
        ]
        for change in wrong { #expect(throws: (any Error).self) { try OwnBible.bring(file(change), to: folder) } }
        let other = place.appending(path: "Altro.json")
        try Data("%PDF-1.5".utf8).write(to: other)
        #expect(throws: (any Error).self) { try OwnBible.bring(other, to: folder) }
        #expect(OwnBible.verses(mark, in: folder) == BookText.verses(mark, .nta))
    }

    @Test func withoutTheFileTheAppGoesOn() {
        #expect(OwnBible.verses(mark, in: folder).count == 16)
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set("nr", forKey: "version")
        #expect(Reader(defaults: defaults).version == (Version.nuova.isAvailable ? .nuova : .riveduta))
        let made = Mark(version: .nuova, book: "MAR", start: Spot(verse: 9051, word: 3), end: Spot(verse: 9051, word: 4), shape: .circle, ink: .red)
        #expect(made.inTheRiveduta.start.verse == 9050 && made.inTheRiveduta.shape == .underline)
        #expect(!Passage(made, width: 300, size: 18).text.isEmpty)
    }
}
