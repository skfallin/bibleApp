import CoreGraphics

nonisolated enum Tool: String, CaseIterable, Sendable { case pen, highlighter, eraser }

/// Turns what the hand drew into a mark on the words.
nonisolated enum Recognition {
    /// Points and words share the page's coordinates. Nil when there is nothing to mark.
    static func mark(
        _ stroke: [CGPoint], tool: Tool, ink: Ink, words: [Word], version: Version, book: String) -> Mark? {
        guard !stroke.isEmpty, let first = words.first else { return nil }
        let box = bounds(stroke)
        // A touch of the pen is a dot, as under a question mark; the felt tip needs words to run over.
        guard tool == .pen || max(box.width, box.height) > 6 else { return nil }

        func mark(_ shape: Mark.Shape, _ start: Spot, _ end: Spot, _ strokes: [[CGPoint]] = []) -> Mark {
            Mark(version: version, book: book, start: min(start, end), end: max(start, end), shape: shape, ink: ink, strokes: strokes)
        }

        if tool == .highlighter {
            // On one line the hand may wander; further than that, it runs from word to word like a selection.
            if box.height < first.size * 1.6 {
                guard let hit = along(box, height: -0.24, words) else { return nil }
                return mark(.highlight, hit.first!.spot, hit.last!.spot)
            }
            guard let a = nearest(stroke.first!, words), let b = nearest(stroke.last!, words) else { return nil }
            return mark(.highlight, a.spot, b.spot)
        }

        if isLoop(stroke, box, size: first.size) {
            let inside = words.indices.filter { contains(stroke, CGPoint(x: words[$0].rect.midX, y: words[$0].rect.midY)) }
            // Lines cut in the middle by the loop are not a passage: the drawing stays as it is.
            if let a = inside.first, let b = inside.last, Double(inside.count) >= 0.6 * Double(b - a + 1) {
                return mark(.circle, words[a].spot, words[b].spot)
            }
        } else if box.width > first.size * 0.8, box.height < first.size * 0.8 + box.width * 0.06,
                  length(stroke) < box.width * 2.6, let hit = along(box, height: 0.2, words) {
            return mark(.underline, hit.first!.spot, hit.last!.spot)
        }

        return placed(mark(.free, first.spot, first.spot), [stroke], words)
    }

    // MARK: Free drawings

    /// The same drawing with these strokes, in the page's coordinates, tied to the word where it begins.
    private static func placed(_ mark: Mark, _ strokes: [[CGPoint]], _ words: [Word]) -> Mark? {
        guard let first = strokes.first, !first.isEmpty else { return nil }
        let box = bounds(first)
        guard let word = nearest(CGPoint(x: box.midX, y: box.midY), words) else { return nil }
        var mark = mark
        (mark.start, mark.end, mark.strokes) = (word.spot, word.spot, [])
        let left = words.map(\.rect.minX).min()!, right = words.filter { $0.baseline == word.baseline }.map(\.rect.maxX).max()!
        mark.side = box.midX < left ? .left : box.midX > right ? .right : .over
        // Twice: how far a margin begins depends on how high the drawing is.
        for _ in 0..<2 {
            guard let origin = origin(of: mark, words) else { return nil }
            // Three decimals of a letter are finer than any screen, and keep the file small.
            func em(_ d: CGFloat) -> CGFloat { (d / origin.size * 1000).rounded() / 1000 }
            mark.strokes = strokes.map { $0.map { CGPoint(x: em($0.x - origin.point.x), y: em($0.y - origin.point.y)) } }
        }
        return mark
    }

    /// Where the strokes are measured from: the start of the word, or for a drawing in a margin the edge of the text beside it.
    /// `clear` keeps it past the longest line, where lines are ragged.
    static func origin(of mark: Mark, _ words: [Word], clear: Bool = false) -> (point: CGPoint, size: CGFloat)? {
        let pieces = words.filter { $0.spot == mark.start }
        // Of a word broken in two, the second piece is the one by the left margin.
        guard let word = mark.side == .left ? pieces.last : pieces.first else { return nil }
        var x = word.rect.minX
        if mark.side == .left { x = words.map(\.rect.minX).min()! }
        if mark.side == .right {
            let heights = (mark.strokes.first ?? []).map { word.baseline + $0.y * word.size }
            let top = heights.min() ?? word.baseline, bottom = heights.max() ?? word.baseline
            x = words.filter { clear || $0.baseline == word.baseline || $0.rect.minY < bottom && top < $0.rect.maxY }.map(\.rect.maxX).max()!
        }
        return (CGPoint(x: x, y: word.baseline), word.size)
    }

    /// The strokes in the page's coordinates. None when the drawing is on another page.
    static func strokes(of mark: Mark, _ words: [Word], clear: Bool = false) -> [[CGPoint]] {
        guard let (point, size) = origin(of: mark, words, clear: clear) else { return [] }
        return mark.strokes.map { $0.map { CGPoint(x: point.x + $0.x * size, y: point.y + $0.y * size) } }
    }

    private static func isNear(_ a: [[CGPoint]], _ b: [[CGPoint]], within reach: CGFloat) -> Bool {
        let a = a.joined(), b = b.joined()
        guard !a.isEmpty, !b.isEmpty, bounds(Array(a)).insetBy(dx: -reach, dy: -reach).intersects(bounds(Array(b)).insetBy(dx: -0.5, dy: -0.5))
        else { return false }
        return a.contains { p in b.contains { hypot($0.x - p.x, $0.y - p.y) < reach } }
    }

    /// Drawings of older builds that lie in a margin of this page are tied to it, and what was left out joins them again.
    static func mended(_ marks: [Mark], words: [Word], version: Version, book: String) -> [Mark] {
        var moved: Set<Mark.ID> = []
        let all = marks.map { old in
            guard old.shape == .free, old.side == nil, old.version == version, old.book == book,
                  let new = placed(old, strokes(of: old, words), words), new.side != .over else { return old }
            moved.insert(new.id)
            return new
        }
        guard !moved.isEmpty else { return marks }
        // Joined only once all are in place: each goes into one that came before it, and none is lost on the way.
        return all.reduce(into: []) { $0 = moved.contains($1.id) ? adding($1, to: $0, words: words) : $0 + [$1] }
    }

    /// Adds a mark to the others. The same kind on the same words is replaced; on words that touch, it grows.
    static func adding(_ new: Mark, to marks: [Mark], words: [Word]) -> [Mark] {
        var new = new
        var marks = marks
        if new.shape == .free {
            // Strokes drawn close together, or one right after the other, are one drawing: a star, a letter, a question mark.
            let drawn = strokes(of: new, words)
            guard let size = words.first?.size, let i = marks.lastIndex(where: { old in
                guard old.shape == .free, old.ink == new.ink, old.version == new.version, old.book == new.book else { return false }
                let there = strokes(of: old, words)
                let follows = old.id == marks.last?.id && 0..<1.5 ~= new.date.timeIntervalSince(old.date)
                return !there.isEmpty && (follows || isNear(there, drawn, within: size))
            }), let origin = origin(of: marks[i], words) else { return marks + [new] }
            var whole = marks.remove(at: i)
            whole.strokes += drawn.map { $0.map {
                CGPoint(x: ($0.x - origin.point.x) / origin.size, y: ($0.y - origin.point.y) / origin.size)
            } }
            whole.date = max(whole.date, new.date)
            whole.note = Mark.joined(whole.note, new.note)
            whole.sheets = Mark.joined(whole.sheets, new.sheets)
            return marks + [whole]
        }
        let order = Dictionary(words.enumerated().map { ($1.spot, $0) }, uniquingKeysWith: { $1 })
        func touch(_ a: Spot, _ b: Spot) -> Bool {
            // A verse may go on over the page, where `words` does not reach.
            if a.verse == b.verse { return a.word < b.word && b.word - 1 == a.word }
            // shortcut: two verses split by a page break stay two marks, pass the next page's words to join them.
            guard let i = order[a], let j = words.firstIndex(where: { $0.spot == b }) else { return false }
            return j == i + 1
        }
        func absorb(_ old: Mark) -> Bool {
            new.note = Mark.joined(old.note, new.note)
            new.sheets = Mark.joined(old.sheets, new.sheets)
            return true
        }
        marks.removeAll { old in
            guard old.shape == new.shape, old.version == new.version, old.book == new.book else { return false }
            if new.start <= old.start, old.end <= new.end { return absorb(old) }
            guard new.shape != .circle, old.ink == new.ink else { return false }
            guard old.start <= new.end && new.start <= old.end || touch(old.end, new.start) || touch(new.end, old.start)
            else { return false }
            new.start = min(new.start, old.start)
            new.end = max(new.end, old.end)
            return absorb(old)
        }
        return marks + [new]
    }

    // MARK: Words

    /// Words of the line whose baseline is closest, crossed for at least a third of their width.
    private static func along(_ box: CGRect, height: CGFloat, _ words: [Word]) -> [Word]? {
        func distance(_ w: Word) -> CGFloat { abs(box.midY - w.baseline - height * w.size) }
        guard let line = words.min(by: { distance($0) < distance($1) }), distance(line) < line.size * 0.9 else { return nil }
        let row = words.filter { $0.baseline == line.baseline }
        func overlap(_ w: Word) -> CGFloat { min(box.maxX, w.rect.maxX) - max(box.minX, w.rect.minX) }
        let hit = row.filter { overlap($0) > $0.rect.width / 3 }
        if !hit.isEmpty { return hit }
        return row.max { overlap($0) < overlap($1) }.flatMap { overlap($0) > 0 ? [$0] : nil }
    }

    private static func nearest(_ p: CGPoint, _ words: [Word]) -> Word? {
        func distance(_ w: Word) -> CGFloat {
            // Up and down counts more: the line comes first, then the word.
            hypot(max(w.rect.minX - p.x, 0, p.x - w.rect.maxX), 3 * max(w.rect.minY - p.y, 0, p.y - w.rect.maxY))
        }
        return words.min { distance($0) < distance($1) }
    }

    // MARK: Shapes

    static func bounds(_ points: [CGPoint]) -> CGRect {
        let x = points.map(\.x), y = points.map(\.y)
        return CGRect(x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
    }

    private static func length(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.0.x - $1.1.x, $1.0.y - $1.1.y) }
    }

    /// The end comes back near the beginning, and there is room inside. Overshooting the start is normal.
    private static func isLoop(_ points: [CGPoint], _ box: CGRect, size: CGFloat) -> Bool {
        guard points.count > 7, box.height > size * 0.7, box.width > size * 0.5 else { return false }
        let quarter = points.count / 4
        var gap = CGFloat.infinity
        for a in points.prefix(quarter) { for b in points.suffix(quarter) { gap = min(gap, hypot(a.x - b.x, a.y - b.y)) } }
        let area = abs(zip(points, points.dropFirst() + points.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }) / 2
        return gap < max(size, max(box.width, box.height) * 0.35) && area > box.width * box.height * 0.4
    }

    private static func contains(_ polygon: [CGPoint], _ p: CGPoint) -> Bool {
        let path = CGMutablePath()
        path.addLines(between: polygon)
        path.closeSubpath()
        return path.contains(p, using: .winding)
    }
}
