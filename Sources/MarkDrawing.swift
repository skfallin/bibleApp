import UIKit

extension Ink {
    var colour: UIColor { colour(on: Look.now.paper) }
    var felt: UIColor { felt(on: Look.now.paper) }

    nonisolated func colour(on paper: Paper) -> UIColor {
        if paper.isDark {
            return switch self {
            case .black: paper.ink
            case .red: UIColor(red: 0.96, green: 0.45, blue: 0.39, alpha: 1)
            case .blue: UIColor(red: 0.50, green: 0.71, blue: 0.99, alpha: 1)
            case .green: UIColor(red: 0.47, green: 0.79, blue: 0.55, alpha: 1)
            case .yellow: UIColor(red: 0.96, green: 0.77, blue: 0.30, alpha: 1)
            }
        }
        return switch self {
        case .black: paper.ink
        case .red: UIColor(red: 0.74, green: 0.18, blue: 0.13, alpha: 1)
        case .blue: UIColor(red: 0.12, green: 0.31, blue: 0.62, alpha: 1)
        case .green: UIColor(red: 0.16, green: 0.46, blue: 0.29, alpha: 1)
        case .yellow: UIColor(red: 0.90, green: 0.62, blue: 0.08, alpha: 1)
        }
    }

    /// Laid over the print like felt tip: the letters stay dark.
    nonisolated func felt(on paper: Paper) -> UIColor {
        if paper.isDark {
            // Under light letters the felt has to be dark.
            return switch self {
            case .black: UIColor(white: 0.30, alpha: 1)
            case .red: UIColor(red: 0.45, green: 0.15, blue: 0.12, alpha: 1)
            case .blue: UIColor(red: 0.11, green: 0.26, blue: 0.47, alpha: 1)
            case .green: UIColor(red: 0.10, green: 0.33, blue: 0.17, alpha: 1)
            case .yellow: UIColor(red: 0.40, green: 0.31, blue: 0.04, alpha: 1)
            }
        }
        return switch self {
        case .black: UIColor(white: 0.80, alpha: 1)
        case .red: UIColor(red: 1, green: 0.74, blue: 0.68, alpha: 1)
        case .blue: UIColor(red: 0.70, green: 0.84, blue: 1, alpha: 1)
        case .green: UIColor(red: 0.74, green: 0.92, blue: 0.70, alpha: 1)
        case .yellow: UIColor(red: 1, green: 0.88, blue: 0.40, alpha: 1)
        }
    }
}

/// Draws marks on a page and tells which one a point touches.
nonisolated enum MarkDrawing {
    static let lineWidth: CGFloat = 0.1
    static let feltHeight: CGFloat = 1.02

    /// The part of a mark that falls on this page. Empty when none does.
    static func path(_ mark: Mark, words: [Word], width: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        if mark.shape == .free {
            guard let anchor = words.first(where: { $0.spot == mark.start }) else { return path }
            let strokes = mark.strokes.map { $0.map {
                CGPoint(x: anchor.rect.minX + $0.x * anchor.size, y: anchor.baseline + $0.y * anchor.size)
            } }
            for stroke in strokes { path.append(smooth(stroke)) }
            // With another font the word may sit near the edge: the drawing stays on the paper.
            let box = path.bounds
            let shift = box.minX < 4 ? 4 - box.minX : box.maxX > width - 4 ? max(width - 4 - box.maxX, 4 - box.minX) : 0
            path.apply(CGAffineTransform(translationX: shift, y: 0))
            return path
        }
        let rows = rows(mark, words)
        guard let size = words.first?.size else { return path }
        var random = Scatter(mark.id)
        switch mark.shape {
        case .underline:
            for row in rows {
                let y = row.maxY - size * 0.05
                let from = CGPoint(x: row.minX - size * 0.06, y: y + random.next(size * 0.05))
                let to = CGPoint(x: row.maxX + size * 0.08, y: y + random.next(size * 0.05))
                path.move(to: from)
                path.addCurve(
                    to: to,
                    controlPoint1: CGPoint(x: from.x + (to.x - from.x) * 0.3, y: from.y + size * 0.05 + random.next(size * 0.05)),
                    controlPoint2: CGPoint(x: from.x + (to.x - from.x) * 0.7, y: to.y - size * 0.03 + random.next(size * 0.05)))
            }
        case .highlight:
            for row in rows {
                let left = row.minX - size * 0.1, right = row.maxX + size * 0.1
                let top = row.midY - size * feltHeight / 2, bottom = row.midY + size * feltHeight / 2
                path.move(to: CGPoint(x: left + random.next(1), y: top + random.next(1)))
                path.addLine(to: CGPoint(x: right + random.next(1.5), y: top + random.next(1)))
                path.addLine(to: CGPoint(x: right + random.next(1.5), y: bottom + random.next(1)))
                path.addLine(to: CGPoint(x: left + random.next(1), y: bottom + random.next(1)))
                path.close()
            }
        case .circle:
            // Lines that share no column, such as the end of one and the start of the next, get a loop each.
            var groups: [[CGRect]] = []
            for row in rows {
                if let above = groups.last?.last, min(above.maxX, row.maxX) - max(above.minX, row.minX) > size {
                    groups[groups.count - 1].append(row)
                } else { groups.append([row]) }
            }
            for group in groups { path.append(group.count == 1 ? loop(group[0], size, &random) : fence(group, size)) }
        case .free, .page, .note: break
        }
        return path
    }

    /// An echo is a mark made in another version: a paler felt tip, or a dashed line.
    static func paint(_ mark: Mark, words: [Word], width: CGFloat, echo: Bool = false, on paper: Paper = .ivory) {
        let path = path(mark, words: words, width: width)
        guard !path.isEmpty, let size = words.first?.size, let context = UIGraphicsGetCurrentContext() else { return }
        if mark.shape == .highlight {
            context.saveGState()
            mark.ink.felt(on: paper).setFill()
            path.fill(with: paper.isDark ? .screen : .multiply, alpha: echo ? 0.55 : 1)
            context.restoreGState()
        } else {
            mark.ink.colour(on: paper).setStroke()
            path.lineWidth = size * lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            if echo { path.setLineDash([size * 0.3, size * 0.3], count: 2, phase: 0) }
            path.stroke()
        }
    }

    /// Where the marks beside this line were made, on the left of the text: the buttons cover the right.
    static func paintOrigins(_ versions: [Version], beside word: Word, margin: CGFloat, on paper: Paper = .ivory) {
        let font = UIFont(name: "IowanOldStyle-Italic", size: 9.5) ?? .italicSystemFont(ofSize: 9)
        for (i, version) in versions.enumerated() {
            let text = NSAttributedString(string: version.short, attributes: [
                .font: font, .foregroundColor: paper.ink.withAlphaComponent(0.75),
            ])
            text.draw(at: CGPoint(x: margin - 5 - text.size().width, y: word.baseline - font.ascender + CGFloat(i) * font.lineHeight))
        }
    }

    /// Where the reading stopped: a small ribbon hanging under the number of the verse.
    static func paintRibbon(under number: CGPoint, size: CGFloat, on paper: Paper) {
        let width = size * 0.34, height = size * 0.5, x = number.x - width / 2, y = number.y + size * 0.14
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: x + width, y: y))
        path.addLine(to: CGPoint(x: x + width, y: y + height))
        path.addLine(to: CGPoint(x: x + width / 2, y: y + height - width * 0.45))
        path.addLine(to: CGPoint(x: x, y: y + height))
        path.close()
        paper.accent.setFill()
        path.fill()
    }

    /// The one mark the eraser takes at this point: of those over each other the smallest, a ring before the line
    /// under its whole sentence, then the latest.
    static func touched(_ marks: [Mark], at p: CGPoint, words: [Word], width: CGFloat, reach: CGFloat = 9) -> Mark? {
        func extent(_ mark: Mark) -> Int { mark.shape == .free ? 0 : words.count { mark.start <= $0.spot && $0.spot <= mark.end } }
        return marks.filter { touches($0, p, words: words, width: width, reach: reach) }
            .min { (extent($0), $1.date) < (extent($1), $0.date) }
    }

    static func touches(_ mark: Mark, _ p: CGPoint, words: [Word], width: CGFloat, reach: CGFloat = 9) -> Bool {
        if !mark.isDrawn { return false }
        // A ring goes past its words, over the ones beside them.
        if mark.shape == .free || mark.shape == .circle {
            let isOnInk = path(mark, words: words, width: width).cgPath
                .copy(strokingWithWidth: reach * 2, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(p)
            if isOnInk || mark.shape == .free { return isOnInk }
        }
        return rows(mark, words).contains { $0.insetBy(dx: -reach / 2, dy: -reach / 2).contains(p) }
    }

    /// Through the middle of each pair of points, so the line has no corners.
    static func smooth(_ points: [CGPoint]) -> UIBezierPath {
        let path = UIBezierPath()
        guard let first = points.first, let last = points.last else { return path }
        // A nib set down leaves more ink than one passing by: the dot of a question mark has to be seen.
        if points.allSatisfy({ abs($0.x - first.x) < 2 && abs($0.y - first.y) < 2 }) {
            // Two short lines, not a ring: the eraser would miss the middle of a ring.
            for (x, y) in [(0.7, 0), (0, 0.7)] {
                path.move(to: CGPoint(x: last.x - x, y: last.y - y))
                path.addLine(to: CGPoint(x: last.x + x, y: last.y + y))
            }
            return path
        }
        path.move(to: first)
        for (a, b) in zip(points, points.dropFirst()) {
            path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), controlPoint: a)
        }
        path.addLine(to: last)
        return path
    }

    /// One box per line, from the first marked word to the last.
    private static func rows(_ mark: Mark, _ words: [Word]) -> [CGRect] {
        var rows: [(baseline: CGFloat, box: CGRect)] = []
        for word in words where mark.start <= word.spot && word.spot <= mark.end {
            if rows.last?.baseline == word.baseline { rows[rows.count - 1].box = rows[rows.count - 1].box.union(word.rect) }
            else { rows.append((word.baseline, word.rect)) }
        }
        return rows.map(\.box)
    }

    /// A hand goes a little past where it began, and never on the same line.
    private static func loop(_ row: CGRect, _ size: CGFloat, _ random: inout Scatter) -> UIBezierPath {
        let a = row.width / 2 + size * 0.42, b = row.height / 2 + size * 0.2
        let start = -2.3 + random.next(0.25), turn = 2 * CGFloat.pi + 0.35
        let tilt = random.next(size * 0.05)
        let points = (0...72).map { i -> CGPoint in
            let t = CGFloat(i) / 72, angle = start + t * turn
            let grow = 1 + (t - 0.5) * 0.09 * min(1, size * 3 / a)
            // Squarer than an ellipse, or the first and last letters would be cut.
            let c = cos(angle), s = sin(angle)
            return CGPoint(
                x: row.midX + a * grow * copysign(pow(abs(c), 0.72), c),
                y: row.midY + b * (1 + (t - 0.5) * 0.16) * copysign(pow(abs(s), 0.72), s) + tilt * c)
        }
        return smooth(points)
    }

    /// Around several lines, following the first and the last word.
    private static func fence(_ rows: [CGRect], _ size: CGFloat) -> UIBezierPath {
        let boxes = rows.map { $0.insetBy(dx: -size * 0.3, dy: -size * 0.16) }
        var right: [CGPoint] = [], left: [CGPoint] = []
        for (i, box) in boxes.enumerated() {
            let top = i == 0 ? box.minY : (boxes[i - 1].maxY + box.minY) / 2
            let bottom = i == boxes.count - 1 ? box.maxY : (box.maxY + boxes[i + 1].minY) / 2
            right += [CGPoint(x: box.maxX, y: top), CGPoint(x: box.maxX, y: bottom)]
            left += [CGPoint(x: box.minX, y: top), CGPoint(x: box.minX, y: bottom)]
        }
        func gap(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        var corners: [CGPoint] = []
        for p in right + left.reversed() where corners.last.map({ gap($0, p) > 1 }) ?? true { corners.append(p) }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: (corners[0].x + corners.last!.x) / 2, y: corners[0].y))
        for (i, corner) in corners.enumerated() {
            let next = corners[(i + 1) % corners.count], previous = corners[(i + corners.count - 1) % corners.count]
            path.addArc(tangent1End: corner, tangent2End: next,
                        radius: min(size * 0.5, gap(corner, next) / 2, gap(corner, previous) / 2))
        }
        path.closeSubpath()
        return UIBezierPath(cgPath: path)
    }
}

/// The same small irregularities every time a mark is drawn.
nonisolated private struct Scatter {
    private var state: UInt64
    init(_ id: UUID) { state = withUnsafeBytes(of: id.uuid) { $0.loadUnaligned(as: UInt64.self) } | 1 }
    /// Between minus and plus the given amount.
    mutating func next(_ amount: CGFloat) -> CGFloat {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return (CGFloat(state % 2001) / 1000 - 1) * amount
    }
}
