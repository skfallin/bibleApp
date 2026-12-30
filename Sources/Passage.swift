import UIKit

/// The few lines around some marks, laid out like the book so that each falls on the same words.
final class Passage {
    let image: UIImage
    /// What the lines say.
    let text: String

    private static let made = {
        let cache = NSCache<NSString, Passage>()
        cache.totalCostLimit = 40_000_000
        return cache
    }()
    private static var read: (book: String, version: Version, verses: [[String]])?

    static func of(_ entry: Entry, width: CGFloat, size: CGFloat, whole: Bool = false) -> Passage {
        // Drawing more next to a mark changes it without changing its name.
        let marks = entry.marks.map { "\($0.id) \($0.shape) \($0.side?.rawValue ?? "") \($0.date.timeIntervalSince1970) \($0.start) \($0.end)" }.joined(separator: " ")
        let key = "\(marks) \(width) \(size) \(Look.now) \(entry.span.version.isAvailable) \(whole)" as NSString
        if let passage = made.object(forKey: key) { return passage }
        let passage = Passage(entry, width: width, size: size, whole: whole)
        let pixels = passage.image.size.width * passage.image.size.height * passage.image.scale * passage.image.scale
        made.setObject(passage, forKey: key, cost: Int(pixels) * 4)
        return passage
    }

    /// `whole`: all of the verses, unless they are very long.
    init(_ entry: Entry, width: CGFloat, size: CGFloat, whole: Bool = false) {
        // Made on a Bible that is not on this iPhone: the same verses in the Riveduta.
        let isElsewhere = !entry.span.version.isAvailable
        let mark = isElsewhere ? entry.span.inTheRiveduta : entry.span
        let marks = isElsewhere ? entry.marks.map(\.inTheRiveduta) : entry.marks
        // Loops and felt tip reach a little past the words.
        let edge = size * 0.5
        let look = Look.now
        // What was written in a margin needs one here too.
        func margin(_ side: Mark.Side, _ reach: (CGPoint) -> CGFloat) -> CGFloat {
            let most = marks.filter { $0.side == side }.flatMap(\.strokes).joined().map(reach).max() ?? 0
            // shortcut: past a third of the width a drawing goes over the words, make it smaller if anyone writes that wide.
            return min(max(edge, most * size + edge), max(edge, width / 3))
        }
        let left = margin(.left) { -$0.x }, right = margin(.right) { $0.x }
        let layout = BookLayout(text: Self.text(of: mark, size: size), title: "", metrics: PageMetrics(
            size: CGSize(width: width, height: 100_000), spread: false, top: edge, bottom: 0, inner: left, outer: right), look: look)
        let manager = layout.manager, words = layout.words(on: 0)
        var lines: [(top: CGFloat, characters: NSRange)] = []
        if layout.pageCount > 0 {
            manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: manager.textContainers[0])) { fragment, _, _, glyphs, _ in
                // The end of the line: at its start there may be the number of the verse, which stands higher.
                lines.append((edge + fragment.minY + manager.location(forGlyphAt: NSMaxRange(glyphs) - 1).y - size * 0.74,
                              manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)))
            }
        }
        guard !lines.isEmpty else {
            image = UIImage()
            text = ""
            return
        }

        let boxes = marks.map { mark in
            mark.shape == .note
                ? words.filter { mark.start <= $0.spot && $0.spot <= mark.end }.reduce(CGRect.null) { $0.union($1.rect) }
                : MarkDrawing.path(mark, words: words, width: width, clear: true).bounds
        }
        let box = boxes.reduce(CGRect.null) { $0.union($1) }
        func touched(_ box: CGRect) -> [Int] { lines.indices.filter { lines[$0].top < box.maxY && lines[$0].top + size > box.minY } }
        let rows = mark.shape == .page ? [] : boxes.map(touched)
        // A line before the marks and one after them. A long one is cut short, but each has to be seen.
        let isWhole = whole && mark.shape != .page && lines.count <= 14
        let first = isWhole ? 0 : max(0, (rows.compactMap(\.first).min() ?? 0) - 1)
        let most = max(first + 4, (rows.compactMap(\.first).max() ?? 0) + 1)
        let last = isWhole ? lines.count - 1 : min(lines.count - 1, max(first + 2, min((rows.compactMap(\.last).max() ?? 0) + 1, most)))
        // A wide loop on the first line needs room above it, one on the last below.
        let around = mark.shape == .page ? CGRect(x: 0, y: lines[first].top, width: 0, height: 0) : box.insetBy(dx: 0, dy: -size * 0.2)
        let top = min(lines[first].top - edge, max(around.minY, lines[first].top - size * 2))
        let bottom = max(lines[last].top + size + edge, min(around.maxY, lines[last].top + size * 3))

        image = UIGraphicsImageRenderer(size: CGSize(width: width, height: bottom - top)).image { renderer in
            let context = renderer.cgContext
            context.saveGState()
            context.translateBy(x: 0, y: -top)
            let characters = NSUnionRange(lines[first].characters, lines[last].characters)
            manager.drawGlyphs(forGlyphRange: manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil),
                               at: CGPoint(x: left, y: edge))
            // Felt tip goes under the ink.
            for felt in [true, false] {
                for mark in marks where (mark.shape == .highlight) == felt {
                    MarkDrawing.paint(mark, words: words, width: width, clear: true, on: look.paper)
                }
            }
            context.restoreGState()
            // Where the text goes on, the line fades.
            let ramp = CGGradient(colorsSpace: nil, colors: [UIColor(white: 0, alpha: 0.15).cgColor, UIColor.black.cgColor] as CFArray, locations: nil)!
            context.setBlendMode(.destinationIn)
            func fade(from: CGFloat, to: CGFloat) {
                context.drawLinearGradient(ramp, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: .drawsAfterEndLocation)
            }
            if first > 0 { fade(from: 0, to: size * 2) }
            if last < lines.count - 1 { fade(from: bottom - top, to: bottom - top - size * 2) }
        }
        text = (manager.textStorage!.string as NSString)
            .substring(with: NSUnionRange(lines[first].characters, lines[last].characters))
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The verses of a mark. The number of the chapter goes, being in the title of the row.
    private static func text(of mark: Mark, size: CGFloat) -> NSAttributedString {
        guard let book = mark.version.books.first(where: { $0.code == mark.book }) else { return NSAttributedString() }
        if read?.book != mark.book || read?.version != mark.version {
            read = (mark.book, mark.version, BookText.verses(book, mark.version))
        }
        // Of a page only the beginning shows.
        let end = mark.shape == .page ? min(mark.end.verse, mark.start.verse + 5) : mark.end.verse
        let shown = mark.start.verse...max(mark.start.verse, end)
        let chapters = read!.verses.enumerated().map { c, verses in
            verses.enumerated().map { v, verse in shown.contains((c + 1) * 1000 + v + 1) ? verse : "" }
        }
        let all = BookText.compose(name: "", chapters: chapters, size: size, marksAddedWords: mark.version == .diodati, look: Look.now,
                                   jesus: Look.now.jesus == .normal ? [:] : Speech.ranges(mark.book, mark.version, in: read!.verses))
        let out = NSMutableAttributedString()
        all.enumerateAttribute(.verse, in: NSRange(location: 0, length: all.length)) { verse, range, _ in
            if let verse = verse as? Int, shown.contains(verse) { out.append(all.attributedSubstring(from: range)) }
        }
        let heading = "\(mark.start.verse / 1000)\n"
        if mark.start.verse % 1000 == 1, out.string.hasPrefix(heading) {
            out.deleteCharacters(in: NSRange(location: 0, length: heading.utf16.count))
        }
        // Few words to a line: justified they would stand far apart.
        let ragged = NSMutableParagraphStyle()
        ragged.lineSpacing = size * Look.now.leading.space
        out.addAttribute(.paragraphStyle, value: ragged, range: NSRange(location: 0, length: out.length))
        return out
    }
}
