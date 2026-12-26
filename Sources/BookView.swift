import MetalKit
import UIKit

/// The open book: shows pages and lets a finger turn them.
final class BookView: MTKView {
    // Keep in step with Shaders.metal.
    private struct Uniforms {
        var page = SIMD2<Float>.zero
        var normal = SIMD2<Float>(1, 0)
        var tangent = SIMD2<Float>.zero
        var originX: Float = 0
        var radius: Float = 0
        var maxRadius: Float = 1
        var side: Float = 1
        var corner: Float = 38
        var pixel: Float = 1
        var crease: Float = 1
        var turning: Float = 0
    }

    private let text: NSAttributedString
    private let title: String
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var layout: BookLayout?
    /// One per shape of the device, so folding back and forth paginates only once.
    private var layouts: [PageMetrics: BookLayout] = [:]
    private var textures: [Int: MTLTexture] = [:]
    /// First visible page.
    private var page = 0
    /// Survives repagination, unlike the page number.
    private var anchor = 0
    private(set) var turn: PageTurn?
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0

    private var touch: UITouch?
    private var touchStart = CGPoint.zero
    private var samples: [(time: TimeInterval, point: CGPoint)] = []

    init(text: NSAttributedString, title: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { fatalError("Metal is required") }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "bookVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "bookFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        self.text = text
        self.title = title
        self.queue = queue
        pipeline = try! device.makeRenderPipelineState(descriptor: descriptor)
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        isPaused = true
        enableSetNeedsDisplay = true
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityTraits = [.staticText, .causesPageTurn]
        // iOS photographs the app on its way out and shows that picture on return: never leave a sheet in mid-air.
        NotificationCenter.default.addObserver(
            self, selector: #selector(leave), name: UIApplication.willResignActiveNotification, object: nil)
        // The last frame before leaving may have found no drawable.
        NotificationCenter.default.addObserver(
            self, selector: #selector(comeBack), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    private var step: Int { layout?.metrics.spread == true ? 2 : 1 }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let spread = bounds.width > bounds.height && bounds.width >= 800
        let safe = safeAreaInsets
        let side = max(safe.left, safe.right)
        let metrics = PageMetrics(
            size: CGSize(width: spread ? bounds.width / 2 : bounds.width, height: bounds.height), spread: spread,
            top: max(safe.top, 24) + 30, bottom: max(safe.bottom, 12) + 38,
            inner: spread ? 34 : max(side, 26), outer: max(side, spread ? 34 : 26))
        guard metrics != layout?.metrics else { return }
        settle()
        textures = [:]
        let layout = layouts[metrics] ?? BookLayout(text: text, title: title, metrics: metrics)
        layouts[metrics] = layout
        self.layout = layout
        show(layout.page(containing: anchor), keepingAnchor: true)
        #if DEBUG
        applyDebugPose()
        #endif
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    private func show(_ newPage: Int, keepingAnchor: Bool = false) {
        guard let layout else { return }
        page = newPage - newPage % step
        if !keepingAnchor { anchor = layout.firstCharacter(of: page) }
        accessibilityLabel = (page..<page + step).map(layout.text(of:)).joined(separator: "\n")
        textures = textures.filter { abs($0.key - page) <= 2 * step }
        setNeedsDisplay()
        // Prepare the neighbours once this frame is out, so a swipe never waits for text drawing.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for p in self.page - self.step..<self.page + 2 * self.step { _ = self.texture(p) }
        }
    }

    private func texture(_ page: Int) -> MTLTexture? {
        if let cached = textures[page] { return cached }
        guard let layout, let device else { return nil }
        let scale = contentScaleFactor
        let w = Int((layout.metrics.size.width * scale).rounded()), h = Int((layout.metrics.size.height * scale).rounded())
        guard let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            let data = context.data else { return nil }
        context.translateBy(x: 0, y: CGFloat(h))
        context.scaleBy(x: scale, y: -scale)
        UIGraphicsPushContext(context)
        layout.draw(page: page)
        UIGraphicsPopContext()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: w * 4)
        textures[page] = texture
        return texture
    }

    // MARK: Drawing

    override func draw(_ rect: CGRect) {
        guard let layout, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        let m = layout.metrics
        var u = Uniforms()
        u.page = SIMD2(Float(m.size.width), Float(m.size.height))
        u.originX = m.spread ? Float(m.size.width) : 0
        u.pixel = Float(1 / contentScaleFactor)
        u.crease = m.spread ? 1 : 0.35
        u.maxRadius = maxRadius

        // Page numbers in the order the shader wants them: still, front, back, under.
        var order = m.spread ? [page, page + 1, page + 2, page + 3] : [page, page, page, page + 1]
        if let turn {
            if turn.direction == .backward {
                order = m.spread ? [page + 1, page, page - 1, page - 2] : [page, page - 1, page - 1, page]
            }
            u.side = turn.side
            let held = Fold.clamp(finger: turn.finger, edge: turn.edge, height: u.page.y, maxRadius: maxRadius)
            if let fold = Fold.make(edge: turn.edge, finger: held, height: u.page.y, maxRadius: maxRadius) {
                u.normal = fold.normal
                u.tangent = fold.tangent
                u.radius = fold.radius
                u.turning = 1
            }
        }
        // A lone sheet has a blank back.
        if !m.spread { order[2] = -1 }

        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        for (i, p) in order.enumerated() where u.turning > 0 || i < 2 {
            encoder.setFragmentTexture(texture(p), index: i)
        }
        if u.turning == 0 {
            let filler = texture(order[1])
            encoder.setFragmentTexture(filler, index: 2)
            encoder.setFragmentTexture(filler, index: 3)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private var maxRadius: Float { Float((layout?.metrics.size.width ?? 400) * 0.07) }

    // MARK: Turning

    private func begin(_ direction: PageTurn.Direction, at point: CGPoint) {
        guard let layout else { return }
        let blocked = direction == .forward ? page + step >= layout.pageCount : page == 0
        turn = PageTurn(direction: direction, single: !layout.metrics.spread,
                        width: Float(layout.metrics.size.width), touch: book(point), blocked: blocked)
        startLink()
    }

    private func finish(_ outcome: PageTurn.Outcome) {
        guard let direction = turn?.direction else { return }
        turn = nil
        stopLink()
        if outcome == .turned { show(page + (direction == .forward ? step : -step)) } else { setNeedsDisplay() }
    }

    /// Ends a turn at once, on the page it was heading for, and lets go of the finger.
    private func settle() {
        touch = nil
        guard let turn else { return }
        finish(turn.isCommitted ? .turned : .returned)
    }

    @objc private func leave() {
        settle()
        draw()
    }

    @objc private func comeBack() { setNeedsDisplay() }

    /// Screen point to book coordinates, with the spine at x = 0.
    private func book(_ p: CGPoint) -> SIMD2<Float> {
        let spine = layout?.metrics.spread == true ? bounds.width / 2 : 0
        return SIMD2(Float(p.x - spine), Float(p.y))
    }

    private func startLink() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        lastTick = 0
        self.link = link
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = lastTick == 0 ? 0 : min(link.targetTimestamp - lastTick, 1.0 / 30)
        lastTick = link.targetTimestamp
        if let outcome = turn?.step(Float(dt)) { finish(outcome) } else { draw() }
    }

    /// A turn without a finger: VoiceOver, or reduced motion.
    private func jump(_ direction: PageTurn.Direction) -> Bool {
        guard let layout else { return false }
        let next = page + (direction == .forward ? step : -step)
        guard next >= 0, next < layout.pageCount else { return false }
        UIView.transition(with: self, duration: 0.25, options: .transitionCrossDissolve) {
            self.show(next)
            self.draw()
        }
        return true
    }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        let moved = switch direction {
        case .left, .next: jump(.forward)
        case .right, .previous: jump(.backward)
        default: false
        }
        if moved { UIAccessibility.post(notification: .pageScrolled, argument: "Pagina \(page + 1)") }
        return moved
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Hands closing the device keep touching the screen after the app has been told to leave.
        if let state = window?.windowScene?.activationState, state != .foregroundActive { return }
        let down = event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled } ?? touches
        guard down.count == 1, let first = touches.first else {
            // Two fingers are a pinch, not a swipe: let go of the sheet until all of them have lifted.
            if touch != nil { turn?.release(velocity: .zero) }
            touch = nil
            return
        }
        touch = first
        touchStart = first.location(in: self)
        samples = [(first.timestamp, touchStart)]
        guard let turn else { return }
        if turn.isLanding { finish(.turned) } else { self.turn?.regrab(at: book(touchStart)) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        let point = touch.location(in: self)
        samples.append((touch.timestamp, point))
        samples.removeAll { touch.timestamp - $0.time > 0.08 }
        if turn != nil {
            turn?.drag(to: book(point))
            // Pushed all the way down, the sheet lets go, so the same swipe can lift the next one.
            if let outcome = turn?.landed {
                finish(outcome)
                touchStart = point
                samples = [(touch.timestamp, point)]
            }
            return
        }
        let dx = point.x - touchStart.x
        guard abs(dx) > 6, !UIAccessibility.isReduceMotionEnabled else { return }
        begin(dx < 0 ? .forward : .backward, at: point)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches, cancelled: false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches, cancelled: true) }

    private func end(_ touches: Set<UITouch>, cancelled: Bool) {
        guard let touch, touches.contains(touch) else { return }
        self.touch = nil
        let point = touch.location(in: self)
        if turn != nil {
            var velocity = SIMD2<Float>.zero
            if !cancelled, let first = samples.first, touch.timestamp - first.time > 0.004 {
                let dt = touch.timestamp - first.time
                velocity = SIMD2(Float((point.x - first.point.x) / dt), Float((point.y - first.point.y) / dt))
            }
            turn?.release(velocity: velocity)
        } else if !cancelled, UIAccessibility.isReduceMotionEnabled, abs(point.x - touchStart.x) > 40 {
            _ = jump(point.x < touchStart.x ? .forward : .backward)
        }
    }

    #if DEBUG
    /// Freezes a turn for screenshots: -pose "forward,startX,startY,x,y" in screen points; -page N.
    private func applyDebugPose() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "page") != nil, let layout {
            show(min(max(0, defaults.integer(forKey: "page")), layout.pageCount - 1))
        }
        guard let parts = defaults.string(forKey: "pose")?.split(separator: ","), parts.count == 5 else { return }
        let v = parts.dropFirst().compactMap { Double($0) }
        begin(parts[0] == "forward" ? .forward : .backward, at: CGPoint(x: v[0], y: v[1]))
        turn?.drag(to: book(CGPoint(x: v[2], y: v[3])))
    }
    #endif
}
