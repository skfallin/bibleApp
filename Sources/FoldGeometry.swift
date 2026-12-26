import simd

/// A sheet wrapped around a cylinder. Coordinates: spine at x = 0, sheet at x in 0...width, y down.
nonisolated struct Fold: Equatable {
    /// Unit vector from the finger towards the sheet's resting edge.
    var normal: SIMD2<Float>
    /// A point on the line where the sheet leaves the page.
    var tangent: SIMD2<Float>
    var radius: Float

    /// Where the held edge really goes. Paper bound at the spine cannot reach further than its own distance
    /// from either end of it, less what the curve takes up, and it cannot tilt much while it has barely lifted.
    static func clamp(finger: SIMD2<Float>, edge: SIMD2<Float>, height: Float, maxRadius: Float) -> SIMD2<Float> {
        let anchors = [SIMD2<Float>(0, 0), SIMD2<Float>(0, height)]
        var p = finger
        // Without this a sheet settling at an angle ends as a wide flat triangle that pops away.
        let lift = edge.x - finger.x
        if lift > 0.001 {
            let raised = lift / (0.3 * edge.x)
            let steepest = raised * min(raised, 1)
            p.y = edge.y + lift * steepest * tanh((finger.y - edge.y) / lift / steepest)
        } else {
            p.y = edge.y
        }
        for _ in 0..<24 {
            for a in anchors {
                // Half the curve lies on the spine's side of the midpoint. Without room for it the sheet
                // creases flat through a corner of the spine.
                let length = simd_distance(edge, p)
                let curve = min(.pi * maxRadius, length, max(0, edge.x + p.x)) / 2
                let reach = sqrt(max(0, simd_distance_squared(edge, a) - 2 * curve * length))
                let d = simd_distance(p, a)
                if d > reach { p = a + (p - a) * (reach / d) }
            }
        }
        return p
    }

    /// `finger` must already be clamped. Returns nil when the sheet lies flat.
    static func make(edge: SIMD2<Float>, finger: SIMD2<Float>, height: Float, maxRadius: Float) -> Fold? {
        let length = simd_distance(edge, finger)
        guard length > 0.5 else { return nil }
        let n = (edge - finger) / length
        let middle = (edge + finger) / 2
        let room = max(0, min(simd_dot(middle, n), simd_dot(middle - SIMD2(0, height), n)))
        let r = min(maxRadius, length / .pi, 2 * room / .pi)
        return Fold(normal: n, tangent: middle - n * (.pi * r / 2), radius: r)
    }

    /// Where a point of the flat sheet ends up on screen.
    func place(_ q: SIMD2<Float>) -> SIMD2<Float> {
        let s = simd_dot(q - tangent, normal)
        if s <= 0 { return q }
        let d = s < .pi * radius ? radius * sin(s / radius) : .pi * radius - s
        return q + normal * (d - s)
    }
}
