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

        guard let anchor = nearest(CGPoint(x: box.midX, y: box.midY), words) else { return nil }
        // Three decimals of a letter are finer than any screen, and keep the file small.
        func em(_ d: CGFloat) -> CGFloat { (d / anchor.size * 1000).rounded() / 1000 }
        return mark(.free, anchor.spot, anchor.spot, [stroke.map {
            CGPoint(x: em($0.x - anchor.rect.minX), y: em($0.y - anchor.baseline))
        }])
    }

    /// Adds a mark to the others. The same kind on the same words is replaced; on words that touch, it grows.
    static func adding(_ new: Mark, to marks: [Mark], words: [Word]) -> [Mark] {
        var new = new
        var marks = marks
        if new.shape == .free {
            // Strokes drawn one after the other are one drawing: a star, an arrow, a letter.
            guard let last = marks.last, last.shape == .free, last.ink == new.ink, last.version == new.version,
                  last.book == new.book, new.date.timeIntervalSince(last.date) < 1.5,
                  let from = words.first(where: { $0.spot == new.start }),
                  let to = words.first(where: { $0.spot == last.start }) else { return marks + [new] }
            let moved = new.strokes.map { $0.map {
                CGPoint(x: $0.x + (from.rect.minX - to.rect.minX) / to.size, y: $0.y + (from.baseline - to.baseline) / to.size)
            } }
            marks[marks.count - 1].strokes += moved
            marks[marks.count - 1].date = new.date
            return marks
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
