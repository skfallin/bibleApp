import UIKit

extension NSAttributedString.Key {
    /// Chapter * 1000 + verse.
    nonisolated static let verse = NSAttributedString.Key("bibbia.verse")
}

nonisolated enum BookText {
    @MainActor static var ink: UIColor { Look.now.paper.ink }
    @MainActor static var accent: UIColor { Look.now.paper.accent }
    @MainActor static var shade: UIColor { Look.now.paper.shade }

    /// Chapters of verses. A verse this edition leaves out is empty.
    static func verses(_ book: Book, _ version: Version) -> [[String]] {
        #if STORE
        if version.isOwn { return Array(repeating: [], count: book.chapters) }
        #else
        if version.isOwn { return OwnBible.verses(book, version) }
        #endif
        // Bundled with the app: a missing file is a build error, not a runtime condition.
        let url = Bundle.main.url(forResource: book.code, withExtension: "json", subdirectory: "Bible/\(version.rawValue)")!
        return try! JSONDecoder().decode([[String]].self, from: Data(contentsOf: url))
    }

    static func load(_ book: Book, _ version: Version, size: CGFloat = 18, look: Look = Look()) -> NSAttributedString {
        let verses = verses(book, version)
        return compose(name: book.name, chapters: verses, size: size, marksAddedWords: version == .diodati, look: look,
                       jesus: look.jesus == .normal ? [:] : Speech.ranges(book.code, version, in: verses))
    }

    /// How many characters into its verse a word is, counting the number of the verse or of the chapter.
    static func offset(of spot: Spot, in verses: [[String]], _ version: Version) -> Int {
        let chapter = spot.verse / 1000, number = spot.verse % 1000
        guard verses.indices.contains(chapter - 1), verses[chapter - 1].indices.contains(number - 1) else { return 0 }
        let text = words(verses[chapter - 1][number - 1], marksAddedWords: version == .diodati).map(\.text).joined()
        let before = number == 1 ? "\(chapter)\n" : "\(number)\u{202F}"
        let words = text.split(whereSeparator: \.isWhitespace)
        guard words.indices.contains(spot.word) else { return 0 }
        return before.utf16.count + text[..<words[spot.word].startIndex].utf16.count
    }

    /// The words of a verse as a `Spot` counts them.
    static func tokens(of verse: Int, in verses: [[String]], _ version: Version) -> [Substring] {
        let chapter = verse / 1000 - 1, number = verse % 1000 - 1
        guard verses.indices.contains(chapter), verses[chapter].indices.contains(number) else { return [] }
        return words(verses[chapter][number], marksAddedWords: version == .diodati).map(\.text).joined().split(whereSeparator: \.isWhitespace)
    }

    /// Diodati puts the words he added for clarity in brackets; printed editions set them in italics.
    static func words(_ verse: String, marksAddedWords: Bool) -> [(text: String, added: Bool)] {
        guard marksAddedWords else { return [(verse, false)] }
        return verse.split(separator: "[", omittingEmptySubsequences: false).enumerated().flatMap { i, part -> [(text: String, added: Bool)] in
            guard i > 0, let end = part.firstIndex(of: "]") else { return [(String(part), false)] }
            return [(String(part[..<end]), true), (String(part[part.index(after: end)...]), false)]
        }.filter { !$0.text.isEmpty }
    }

    static func compose(name: String, chapters: [[String]], size: CGFloat, marksAddedWords: Bool = false, look: Look = Look(),
                        jesus: [Int: [Range<Int>]] = [:]) -> NSAttributedString {
        let face = look.typeface, ink = look.paper.ink, accent = look.paper.accent
        let font = UIFont(name: face.roman, size: size) ?? .systemFont(ofSize: size)
        let italic = UIFont(name: face.italic, size: size) ?? .italicSystemFont(ofSize: size)
        let display = font.withSize(size * 2)
        let numeral = UIFont(name: face.bold, size: size * 0.6) ?? font

        let title = NSMutableParagraphStyle()
        title.alignment = .center
        title.paragraphSpacing = size * 0.6
        let heading = NSMutableParagraphStyle()
        heading.alignment = .center
        heading.paragraphSpacingBefore = size * 1.2
        heading.paragraphSpacing = size * 0.4
        let body = NSMutableParagraphStyle()
        body.alignment = .justified
        body.hyphenationFactor = 1
        body.lineSpacing = size * look.leading.space

        let out = NSMutableAttributedString(
            string: name + "\n", attributes: [.font: display, .foregroundColor: ink, .paragraphStyle: title])
        for (c, verses) in chapters.enumerated() {
            let first = (c + 1) * 1000 + 1
            out.append(NSAttributedString(string: "\(c + 1)\n", attributes: [
                .font: font.withSize(size * 1.45), .foregroundColor: accent, .paragraphStyle: heading, .verse: first]))
            for (v, verse) in verses.enumerated() where !verse.isEmpty {
                let id = first + v
                if v > 0 {
                    // Narrow no-break space keeps the number with its first word.
                    out.append(NSAttributedString(string: "\(v + 1)\u{202F}", attributes: [
                        .font: numeral, .foregroundColor: accent, .baselineOffset: size * 0.32,
                        .paragraphStyle: body, .verse: id]))
                }
                let start = out.length
                for part in words(verse, marksAddedWords: marksAddedWords) + [(" ", false)] {
                    out.append(NSAttributedString(string: part.text, attributes: [
                        .font: part.added ? italic : font, .foregroundColor: ink, .paragraphStyle: body, .verse: id,
                        .languageIdentifier: "it"]))
                }
                if let colour = look.jesus.ink(on: look.paper) {
                    for said in jesus[id] ?? [] {
                        out.addAttribute(.foregroundColor, value: colour, range: NSRange(location: start + said.lowerBound, length: said.count))
                    }
                }
            }
            // The chapter's last space becomes the end of its paragraph.
            out.mutableString.replaceCharacters(in: NSRange(location: out.length - 1, length: 1), with: "\n")
        }
        return out
    }
}
