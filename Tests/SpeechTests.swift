import Testing
import UIKit
@testable import Bibbia

struct SpeechTests {
    nonisolated static let bundled: [Version] = [.riveduta, .diodati, .libera, .nta, .aperta]

    private func said(_ verse: Int, _ code: String, _ version: Version) throws -> [String] {
        let book = try #require(version.books.first { $0.code == code })
        let verses = BookText.verses(book, version)
        let text = BookText.words(verses[verse / 1000 - 1][verse % 1000 - 1], marksAddedWords: version == .diodati).map(\.text).joined() as NSString
        return (Speech.ranges(code, version, in: verses)[verse] ?? []).map { text.substring(with: NSRange($0)).trimmingCharacters(in: .whitespaces) }
    }

    @Test(arguments: bundled) func onlyHisWordsAreMarked(version: Version) throws {
        // Nicodemus speaks, then Jesus answers him.
        #expect(try said(3002, "JOH", version) == [])
        let answer = try said(3003, "JOH", version).joined()
        #expect(answer.contains("regno di Dio"))
        #expect(!answer.contains("Gesù"))
        // The woman's answer stays out.
        let water = try said(4007, "JOH", version).joined()
        #expect(water.lowercased().contains("da bere") && !water.contains("Samaria"))
        // A narrative book of the Old Testament has none.
        #expect(Speech.ranges("GEN", version, in: [["In principio"]]).isEmpty)
    }

    /// Every correction finds its words, unless it says there are none.
    @Test func correctionsMatchTheTexts() throws {
        for (version, books) in Speech.corrections {
            for (code, verses) in books {
                for (verse, words) in verses {
                    #expect(try said(verse, code, version).isEmpty == words.isEmpty, "\(version) \(code) \(verse)")
                }
            }
        }
        #expect(try said(10038, "MAR", .riveduta).joined().hasSuffix("battezzato?"))
        #expect(try said(6067, "JOH", .nta) == ["“Volete andarvene anche voi?”"])
    }

    @Test(arguments: Paper.allCases) func colourReadsOnPaper(paper: Paper) {
        func light(_ colour: UIColor) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
            colour.getRed(&r, green: &g, blue: &b, alpha: nil)
            let l = [r, g, b].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
        }
        for colour in [JesusColor.red, .blue] {
            let pair = [light(colour.ink(on: paper)!), light(paper.page)].sorted()
            #expect((pair[1] + 0.05) / (pair[0] + 0.05) >= 4.5, "\(paper) \(colour)")
        }
    }

    @Test func theSettingColoursTheText() throws {
        let book = try #require(Version.riveduta.books.first { $0.code == "JOH" })
        func coloured(_ jesus: JesusColor) -> Int {
            let look = Look(jesus: jesus), text = BookText.load(book, .riveduta, look: look)
            var count = 0
            text.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: text.length)) { colour, range, _ in
                if let ink = jesus.ink(on: look.paper), colour as? UIColor == ink { count += range.length }
            }
            return count
        }
        #expect(coloured(.normal) == 0)
        #expect(coloured(.red) > 10_000)
        #expect(coloured(.red) == coloured(.blue))
    }
}
