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
    static let paper = UIColor(red: 0.955, green: 0.918, blue: 0.862, alpha: 1)

    let metrics: PageMetrics
    let title: String
    private let storage: NSTextStorage
    let manager = NSLayoutManager()
    private let hyphenation = Hyphenation()
    private var ranges: [NSRange] = []

    init(text: NSAttributedString, title: String, metrics: PageMetrics) {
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

    func text(of page: Int) -> String {
        ranges.indices.contains(page) ? (storage.string as NSString).substring(with: ranges[page]) : ""
    }

    /// Draws into the current UIKit context. Pages past either end of the book are blank paper.
    func draw(page: Int) {
        Self.paper.setFill()
        UIRectFill(CGRect(origin: .zero, size: metrics.size))
        guard ranges.indices.contains(page) else { return }

        let x = metrics.isLeft(page) ? metrics.outer : metrics.inner
        let glyphs = manager.glyphRange(for: manager.textContainers[page])
        manager.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: x, y: metrics.top))

        let centre = x + metrics.textSize.width / 2
        let number = NSAttributedString(string: "\(page + 1)", attributes: [
            .font: UIFont(name: "IowanOldStyle-Bold", size: 12) ?? .boldSystemFont(ofSize: 12),
            .foregroundColor: BookText.ink])
        number.draw(at: CGPoint(x: centre - number.size().width / 2, y: metrics.size.height - metrics.bottom + 16))

        guard page > 0, let verse = storage.attribute(.verse, at: ranges[page].location, effectiveRange: nil) as? Int
        else { return }
        let header = NSAttributedString(string: "\(title) \(verse / 1000)", attributes: [
            .font: UIFont(name: "IowanOldStyle-Italic", size: 13) ?? .italicSystemFont(ofSize: 13),
            .foregroundColor: BookText.ink.withAlphaComponent(0.7)])
        header.draw(at: CGPoint(x: centre - header.size().width / 2, y: metrics.top - 28))
    }
}
