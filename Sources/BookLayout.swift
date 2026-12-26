import UIKit

nonisolated struct PageMetrics: Hashable {
    var size: CGSize
    /// Two facing pages, or one on its own.
    var spread: Bool
    var top: CGFloat
    var bottom: CGFloat
    /// Margins next to the spine and at the free edge.
    var inner: CGFloat
    var outer: CGFloat

    var textSize: CGSize {
        CGSize(width: max(80, size.width - inner - outer), height: max(80, size.height - top - bottom))
    }

    /// Even pages lie on the left of a spread.
    func isLeft(_ page: Int) -> Bool { spread && page.isMultiple(of: 2) }
}

/// A word on a page, or the piece of it that fits on a line.
nonisolated struct Word: Equatable, Sendable {
    var spot: Spot
    /// From the ascenders to the descenders, in page coordinates.
    var rect: CGRect
    var baseline: CGFloat
    /// Of the font.
    var size: CGFloat
}

/// TextKit alone would leave "45-" or "E-" at the end of a line.
nonisolated private final class Hyphenation: NSObject, NSLayoutManagerDelegate {
    func layoutManager(_ manager: NSLayoutManager, shouldBreakLineByHyphenatingBeforeCharacterAt i: Int) -> Bool {
        guard let text = manager.textStorage?.string as NSString?, i >= 2, i + 2 <= text.length else { return false }
        return text.substring(with: NSRange(location: i - 2, length: 4)).allSatisfy(\.isLetter)
    }
}

/// Splits a text into pages and draws them.
/// Built away from the main thread, then only read on it.
nonisolated final class BookLayout: @unchecked Sendable {
    @MainActor static var paper: UIColor { Look.now.paper.page }

    let metrics: PageMetrics
    let title: String
    let look: Look
    private let storage: NSTextStorage
    let manager = NSLayoutManager()
    private let hyphenation = Hyphenation()
    private var ranges: [NSRange] = []

    init(text: NSAttributedString, title: String, metrics: PageMetrics, look: Look = Look()) {
        self.look = look
        self.metrics = metrics
        self.title = title
        storage = NSTextStorage(attributedString: text)
        manager.delegate = hyphenation
        storage.addLayoutManager(manager)
        repeat {
            let container = NSTextContainer(size: metrics.textSize)
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            let glyphs = manager.glyphRange(for: container)
            guard glyphs.length > 0 else { break }
            ranges.append(manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
        } while NSMaxRange(ranges.last!) < storage.length
    }

    var pageCount: Int { ranges.count }
    func range(of page: Int) -> NSRange { ranges[page] }
    func firstCharacter(of page: Int) -> Int { ranges[page].location }
    func page(containing character: Int) -> Int {
        max(0, (ranges.firstIndex { $0.location > character } ?? ranges.count) - 1)
    }

    func verse(at character: Int) -> (verse: Int, offset: Int) {
        guard let verse = storage.attribute(.verse, at: character, effectiveRange: nil) as? Int else { return (0, 0) }
        return (verse, character - self.character(of: verse, offset: 0))
    }

    /// A verse this text does not have leads to the next one.
    func character(of verse: Int, offset: Int) -> Int {
        // The title comes before every verse.
        guard verse > 0 else { return 0 }
        var found = storage.length - 1
        storage.enumerateAttribute(.verse, in: NSRange(location: 0, length: storage.length)) { value, range, stop in
            guard let value = value as? Int, value >= verse else { return }
            found = range.location + (value == verse ? min(offset, range.length - 1) : 0)
            stop.pointee = true
        }
        return found
    }

    /// The words of a page in reading order. A word broken at the end of a line comes in two pieces with the same spot.
    func words(on page: Int) -> [Word] {
        guard ranges.indices.contains(page) else { return [] }
        let x = metrics.isLeft(page) ? metrics.outer : metrics.inner
        let string = storage.string as NSString
        var out: [Word] = []
        var i = ranges[page].location
        while i < NSMaxRange(ranges[page]) {
            var whole = NSRange()
            let verse = storage.attribute(
                .verse, at: i, longestEffectiveRange: &whole, in: NSRange(location: 0, length: storage.length)) as? Int
            i = NSMaxRange(whole)
            guard let verse else { continue }
            var index = 0
            var start = whole.location
            for end in whole.location...NSMaxRange(whole) {
                let space = end == NSMaxRange(whole)
                    || Character(UnicodeScalar(string.character(at: end)) ?? "a").isWhitespace
                guard space else { continue }
                defer { start = end + 1 }
                guard end > start else { continue }
                // The number of the verse or of the chapter.
                if start == whole.location, storage.attribute(.foregroundColor, at: start, effectiveRange: nil) as? UIColor == look.paper.accent { continue }
                defer { index += 1 }
                let range = NSIntersectionRange(NSRange(location: start, length: end - start), ranges[page])
                guard range.length > 0 else { continue }
                let size = (storage.attribute(.font, at: start, effectiveRange: nil) as? UIFont)?.pointSize ?? 18
                var glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                while glyphs.length > 0 {
                    var line = NSRange()
                    let fragment = manager.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: &line)
                    let piece = NSIntersectionRange(glyphs, line)
                    let box = manager.boundingRect(forGlyphRange: piece, in: manager.textContainers[page])
                    let baseline = metrics.top + fragment.minY + manager.location(forGlyphAt: piece.location).y
                    out.append(Word(
                        spot: Spot(verse: verse, word: index),
                        rect: CGRect(x: x + box.minX, y: baseline - size * 0.74, width: box.width, height: size),
                        baseline: baseline, size: size))
                    glyphs = NSRange(location: NSMaxRange(piece), length: NSMaxRange(glyphs) - NSMaxRange(piece))
                }
            }
        }
        return out
    }

    /// Under the middle of the number of a verse, or of the chapter for its first verse.
    func number(of verse: Int, on page: Int) -> CGPoint? {
        let start = character(of: verse, offset: 0)
        guard ranges.indices.contains(page), NSLocationInRange(start, ranges[page]), self.verse(at: start).verse == verse else { return nil }
        let digits = "\(verse % 1000 == 1 ? verse / 1000 : verse % 1000)".count
        let glyph = manager.glyphIndexForCharacter(at: start), after = manager.glyphIndexForCharacter(at: start + digits)
        let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        // A bounding box would take in the wide space before the number too.
        let from = manager.location(forGlyphAt: glyph), to = manager.location(forGlyphAt: after)
        return CGPoint(x: (metrics.isLeft(page) ? metrics.outer : metrics.inner) + line.minX + (from.x + to.x) / 2,
                       y: metrics.top + line.minY + from.y)
    }

    func text(of page: Int) -> String {
        ranges.indices.contains(page) ? (storage.string as NSString).substring(with: ranges[page]) : ""
    }

    /// Draws into the current UIKit context. Pages past either end of the book are blank paper.
    func draw(page: Int) {
        look.paper.page.setFill()
        UIRectFill(CGRect(origin: .zero, size: metrics.size))
        guard ranges.indices.contains(page) else { return }

        let x = metrics.isLeft(page) ? metrics.outer : metrics.inner
        let glyphs = manager.glyphRange(for: manager.textContainers[page])
        manager.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: x, y: metrics.top))

        let centre = x + metrics.textSize.width / 2
        let number = NSAttributedString(string: "\(page + 1)", attributes: [
            .font: UIFont(name: look.typeface.bold, size: 12) ?? .boldSystemFont(ofSize: 12),
            .foregroundColor: look.paper.ink])
        number.draw(at: CGPoint(x: centre - number.size().width / 2, y: metrics.size.height - metrics.bottom + 16))

        guard page > 0, let verse = storage.attribute(.verse, at: ranges[page].location, effectiveRange: nil) as? Int
        else { return }
        let header = NSAttributedString(string: "\(title) \(verse / 1000)", attributes: [
            .font: UIFont(name: look.typeface.italic, size: 13) ?? .italicSystemFont(ofSize: 13),
            .foregroundColor: look.paper.ink.withAlphaComponent(0.7)])
        header.draw(at: CGPoint(x: centre - header.size().width / 2, y: metrics.top - 28))
    }
}
