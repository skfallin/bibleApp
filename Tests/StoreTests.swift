#if STORE
import Foundation
import Testing
@testable import Bibbia

/// The app for the App Store has only the Bibles that come with it.
struct StoreTests {
    @Test func onlyTheBundledBiblesAreThere() {
        #expect(Version.allCases.filter(\.isAvailable) == Version.bundled)
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set("nr", forKey: "version")
        #expect(Reader(defaults: defaults).version == .riveduta)
    }

    @Test func aMarkMadeOnAnImportedBibleStillReads() throws {
        let made = Mark(version: .nuova, book: "MAR", start: Spot(verse: 9051, word: 3), end: Spot(verse: 9051, word: 4), shape: .circle, ink: .red)
        let back = try JSONDecoder().decode(Mark.self, from: JSONEncoder().encode(made))
        #expect(back.version == .nuova)
        #expect(!Passage(Entry([back]), width: 300, size: 18).text.isEmpty)
        #expect(BookText.verses(Book.new[1], .nuova).count == 16)
    }
}
#endif
