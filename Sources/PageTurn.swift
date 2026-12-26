import simd

/// One sheet being turned, from first touch to rest.
/// Works in sheet coordinates: spine at x = 0, resting edge at x = width.
nonisolated struct PageTurn {
    enum Direction { case forward, backward }
    enum Outcome { case turned, returned }

    let direction: Direction
    let width: Float
    /// Where the sheet's free edge is held, when flat.
    let edge: SIMD2<Float>
    /// -1 when the sheet starts on the left page, so the maths can treat every turn as a right-hand one.
    let side: Float
    private(set) var finger: SIMD2<Float>
    private(set) var isDragging = true

    private let blocked: Bool
    private let startX: Float
    private let commitX: Float
    private var scale: Float
    private var touchOrigin: SIMD2<Float>
    private var fingerOrigin: SIMD2<Float>
    private var velocity = SIMD2<Float>.zero
    private var targetX: Float = 0

    /// `touch` is in book coordinates: spine at x = 0, left page negative.
    init(direction: Direction, single: Bool, width: Float, touch: SIMD2<Float>, blocked: Bool) {
        self.direction = direction
        self.width = width
        self.blocked = blocked
        side = direction == .backward && !single ? -1 : 1
        edge = SIMD2(width, touch.y)
        // With one page visible, going back brings the previous sheet in from beyond the spine.
        let incoming = direction == .backward && single
        startX = incoming ? -width : width
        commitX = -startX
        let x = touch.x * side
        // The edge starts away from the finger, so it moves a little faster and meets it at the far side.
        let travel = incoming ? width - x : x + width
        scale = blocked ? 0.18 : 2 * width / max(travel, width * 0.8)
        touchOrigin = SIMD2(x, touch.y)
        fingerOrigin = SIMD2(startX, touch.y)
        finger = fingerOrigin
    }

    mutating func drag(to touch: SIMD2<Float>) {
        let delta = SIMD2(touch.x * side, touch.y) - touchOrigin
        finger = fingerOrigin + SIMD2(delta.x * scale, blocked ? delta.y * scale : delta.y)
        finger.x = min(max(finger.x, -width), width)
    }

    /// Takes hold of a sheet that is still falling, without moving it.
    mutating func regrab(at touch: SIMD2<Float>) {
        touchOrigin = SIMD2(touch.x * side, touch.y)
        fingerOrigin = finger
        velocity = .zero
        if !blocked { scale = 1 }
        isDragging = true
    }

    mutating func release(velocity v: SIMD2<Float>) {
        isDragging = false
        velocity = SIMD2(v.x * side * scale, v.y)
        let towardsCommit: Bool
        if abs(velocity.x) > 300 {
            towardsCommit = (velocity.x > 0) == (commitX > 0)
        } else {
            towardsCommit = (finger.x > 0) == (commitX > 0)
        }
        targetX = towardsCommit && !blocked ? commitX : startX
    }

    /// Released, and on its way to the next page.
    var isCommitted: Bool { !isDragging && targetX == commitX }

    /// Nearly landed: a new swipe should start the next sheet instead of catching this one.
    var isLanding: Bool { isCommitted && abs(finger.x - targetX) < width * 0.35 }

    /// Set once the sheet lies flat on either page.
    var landed: Outcome? { finger.x == commitX ? .turned : finger.x == startX ? .returned : nil }

    /// Critically damped spring, exact for any frame duration.
    mutating func step(_ dt: Float) -> Outcome? {
        guard !isDragging else { return nil }
        let omega = 2 * Float.pi / 0.55
        let target = SIMD2(targetX, edge.y)
        let offset = finger - target
        let k = velocity + offset * omega
        let decay = exp(-omega * dt)
        finger = target + (offset + k * dt) * decay
        velocity = (velocity - k * omega * dt) * decay
        // A fast flick overshoots, but paper stops at the page it falls on.
        let past = abs(finger.x) >= width && (finger.x > 0) == (targetX > 0)
        guard past || (simd_length(finger - target) < 0.6 && simd_length(velocity) < 30) else { return nil }
        finger = target
        return targetX == commitX ? .turned : .returned
    }
}
