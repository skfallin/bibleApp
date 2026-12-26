import CoreGraphics

/// How close the open book is held: one book point is `scale` screen points, `origin` is what sits in the screen's corner.
nonisolated struct Zoom: Equatable {
    static let limit: CGFloat = 2.5

    var scale: CGFloat = 1
    var origin = CGPoint.zero

    var isClose: Bool { scale > 1.01 }

    func book(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x / scale, y: origin.y + p.y / scale) }

    /// Follows two fingers: what was between them stays between them. Past the limits it resists.
    mutating func hold(_ point: CGPoint, under finger: CGPoint, scale wanted: CGFloat, in size: CGSize) {
        scale = if wanted > Self.limit { Self.limit + Self.resist(wanted - Self.limit, 1.2) }
            else if wanted < 1 { 1 - Self.resist(1 - wanted, 0.25) } else { wanted }
        origin = CGPoint(x: point.x - finger.x / scale, y: point.y - finger.y / scale)
        let inside = rest(in: size).origin
        guard scale > 1 else { return origin = inside }
        origin.x = inside.x + copysign(Self.resist(abs(origin.x - inside.x), 60), origin.x - inside.x)
        origin.y = inside.y + copysign(Self.resist(abs(origin.y - inside.y), 60), origin.y - inside.y)
    }

    /// The closest place where it can stay.
    func rest(in size: CGSize) -> Zoom {
        let scale = isClose ? min(scale, Self.limit) : 1
        // Coming back from beyond a limit, the middle of the screen stays where it is.
        let middle = book(CGPoint(x: size.width / 2, y: size.height / 2))
        let corner = scale == self.scale ? origin
            : CGPoint(x: middle.x - size.width / 2 / scale, y: middle.y - size.height / 2 / scale)
        return Zoom(scale: scale, origin: CGPoint(
            x: min(max(corner.x, 0), size.width - size.width / scale),
            y: min(max(corner.y, 0), size.height - size.height / scale)))
    }

    mutating func approach(_ target: Zoom, by part: CGFloat) {
        scale += (target.scale - scale) * part
        origin.x += (target.origin.x - origin.x) * part
        origin.y += (target.origin.y - origin.y) * part
    }

    func isNear(_ other: Zoom) -> Bool {
        abs(scale - other.scale) < 0.001 && abs(origin.x - other.origin.x) < 0.2 && abs(origin.y - other.origin.y) < 0.2
    }

    /// Follows less and less, and never goes further than `most`.
    private static func resist(_ over: CGFloat, _ most: CGFloat) -> CGFloat { over * most * 0.55 / (most + 0.55 * over) }
}
