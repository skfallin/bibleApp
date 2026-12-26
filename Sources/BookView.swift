import MetalKit
import UIKit

/// The books of a version follow one another; each starts its own page count.
struct PageID: Hashable {
    var book: Int
    var page: Int
}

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

    private let reader: Reader
    private var version: Version
    private var textSize: Double
    private var books: [Book]
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var metrics: PageMetrics?
    /// This book and its neighbours, per shape of the device, so folding back and forth paginates only once.
    private var layouts: [PageMetrics: [Int: BookLayout]] = [:]
    private var preparing: Task<Void, Never>?
    private var opening: Task<Void, Never>?
    private var textures: [PageID: MTLTexture] = [:]
    /// First visible page.
    private(set) var page = PageID(book: 0, page: 0)
    /// Survives repagination, unlike the page number.
    private var anchor: Place
    private(set) var turn: PageTurn?
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0

    private var touch: UITouch?
    private var touchStart = CGPoint.zero
    private var samples: [(time: TimeInterval, point: CGPoint)] = []

    init(reader: Reader) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { fatalError("Metal is required") }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "bookVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "bookFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        self.reader = reader
        version = reader.version
        textSize = reader.size
        books = reader.version.books
        anchor = reader.place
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

    private var step: Int { metrics?.spread == true ? 2 : 1 }

    // MARK: Layout

    /// Two facing pages only when the device is open and wide.
    static func isSpread(_ size: CGSize) -> Bool { size.width > size.height && size.width >= 800 }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let spread = Self.isSpread(bounds.size)
        let safe = safeAreaInsets
        let side = max(safe.left, safe.right)
        let metrics = PageMetrics(
            size: CGSize(width: spread ? bounds.width / 2 : bounds.width, height: bounds.height), spread: spread,
            top: max(safe.top, 24) + 30, bottom: max(safe.bottom, 12) + 38,
            inner: spread ? 34 : max(side, 26), outer: max(side, spread ? 34 : 26))
        guard metrics != self.metrics else { return }
        settle()
        textures = [:]
        self.metrics = metrics
        openAnchor()
        #if DEBUG
        applyDebugPose()
        #endif
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    /// Follows the reader after a choice made outside the book. Large books take a moment, so the old page stays until then.
    func follow() {
        // Also when the choice went back to what the page shows.
        opening?.cancel()
        let jumped = reader.place != anchor
        guard let metrics, jumped || reader.version != version || reader.size != textSize else { return }
        let (version, size, place) = (reader.version, reader.size, reader.place)
        let restyled = version != self.version || size != textSize
        let books = version.books
        let index = books.firstIndex { $0.code == place.book } ?? 0
        let ready = restyled ? nil : layouts[metrics]?[index]
        opening = Task {
            let layout = if let ready { ready } else { await Self.paginate(books[index], version, size, metrics) }
            guard !Task.isCancelled else { return }
            settle()
            if restyled {
                preparing?.cancel()
                preparing = nil
                layouts = layouts.mapValues { _ in [:] }
                textures = [:]
                (self.version, textSize, self.books) = (version, size, books)
            }
            layouts[metrics, default: [:]][index] = layout
            // Pages turned while a new size was being prepared still count.
            if jumped {
                anchor = place
                if reader.place != place { reader.place = place }
            }
            fade { self.openAnchor() }
        }
    }

    @concurrent nonisolated private static func paginate(
        _ book: Book, _ version: Version, _ size: Double, _ metrics: PageMetrics) async -> BookLayout {
        BookLayout(text: BookText.load(book, version, size: size), title: book.singular, metrics: metrics)
    }

    private func layout(_ book: Int) -> BookLayout? {
        guard let metrics else { return nil }
        if let ready = layouts[metrics]?[book] { return ready }
        let layout = BookLayout(
            text: BookText.load(books[book], version, size: textSize), title: books[book].singular, metrics: metrics)
        layouts[metrics, default: [:]][book] = layout
        return layout
    }

    /// In a spread every book starts on a left page.
    private func count(_ book: Int) -> Int {
        let pages = layout(book)?.pageCount ?? 0
        return pages + pages % step
    }

    /// The page a few leaves away, across books. Nothing past either end of the Bible.
    private func neighbour(_ distance: Int) -> PageID? {
        var id = page
        id.page += distance
        if id.page < 0 {
            guard id.book > 0 else { return nil }
            id.book -= 1
            id.page += count(id.book)
        } else if id.page >= count(id.book) {
            guard id.book + 1 < books.count else { return nil }
            id.page -= count(id.book)
            id.book += 1
        }
        return id
    }

    private func openAnchor() {
        let book = books.firstIndex { $0.code == anchor.book } ?? 0
        guard let layout = layout(book) else { return }
        let page = layout.page(containing: layout.character(of: anchor.verse, offset: anchor.offset))
        show(PageID(book: book, page: page), keepingAnchor: true)
    }

    private func show(_ target: PageID, keepingAnchor: Bool = false) {
        guard let layout = layout(target.book) else { return }
        page = PageID(book: target.book, page: target.page - target.page % step)
        if !keepingAnchor {
            let (verse, offset) = layout.verse(at: layout.firstCharacter(of: page.page))
            anchor = Place(book: books[page.book].code, verse: verse, offset: offset)
            if reader.place != anchor { reader.place = anchor }
        }
        accessibilityLabel = (page.page..<page.page + step).map(layout.text(of:)).joined(separator: "\n")
        setNeedsDisplay()
        // Prepare the neighbours once this frame is out, so a swipe never waits for text drawing.
        DispatchQueue.main.async { [weak self] in self?.prepare() }
    }

    /// Away from the main thread, the neighbouring books, then this one as it is when the device is folded the other way.
    /// Meanwhile, the textures around this page.
    private func prepare() {
        guard let metrics else { return }
        let near = page.book - 1...page.book + 1
        for key in layouts.keys { layouts[key] = layouts[key]?.filter { near.contains($0.key) } }
        let missing = near.filter { books.indices.contains($0) && layouts[metrics]?[$0] == nil }
        let wanted = missing.map { (metrics, $0) }
            + layouts.filter { $0.value[page.book] == nil }.map { ($0.key, page.book) }
        if preparing == nil, let (metrics, next) = wanted.first {
            let (book, version, size) = (books[next], version, textSize)
            preparing = Task {
                let layout = await Self.paginate(book, version, size, metrics)
                guard !Task.isCancelled else { return }
                preparing = nil
                layouts[metrics, default: [:]][next] = layout
                prepare()
            }
        }
        let last = count(page.book)
        let around = (-step..<2 * step).filter { distance in
            let target = page.page + distance
            return !(target < 0 && missing.contains(page.book - 1) || target >= last && missing.contains(page.book + 1))
        }.compactMap(neighbour)
        textures = textures.filter { around.contains($0.key) }
        for id in around { _ = texture(id) }
    }

    private func fade(_ change: @escaping () -> Void) {
        UIView.transition(with: self, duration: 0.25, options: .transitionCrossDissolve) {
            change()
            self.draw()
        }
    }

    /// Without a page, blank paper.
    private func texture(_ id: PageID?) -> MTLTexture? {
        let id = id ?? PageID(book: page.book, page: -1)
        if let cached = textures[id] { return cached }
        guard let layout = layout(id.book), let device else { return nil }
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
        layout.draw(page: id.page)
        UIGraphicsPopContext()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: w * 4)
        textures[id] = texture
        return texture
    }

    // MARK: Drawing

    override func draw(_ rect: CGRect) {
        guard let m = metrics, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        var u = Uniforms()
        u.page = SIMD2(Float(m.size.width), Float(m.size.height))
        u.originX = m.spread ? Float(m.size.width) : 0
        u.pixel = Float(1 / contentScaleFactor)
        u.crease = m.spread ? 1 : 0.35
        u.maxRadius = maxRadius

        // Distances from this page in the order the shader wants them: still, front, back, under.
        var order: [Int?] = m.spread ? [0, 1, 2, 3] : [0, 0, nil, 1]
        if let turn {
            if turn.direction == .backward {
                order = m.spread ? [1, 0, -1, -2] : [0, -1, nil, 0]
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

        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        for (i, p) in order.enumerated() where u.turning > 0 || i < 2 {
            // A lone sheet has a blank back.
            encoder.setFragmentTexture(texture(p.flatMap(neighbour)), index: i)
        }
        if u.turning == 0 {
            let filler = texture(order[1].flatMap(neighbour))
            encoder.setFragmentTexture(filler, index: 2)
            encoder.setFragmentTexture(filler, index: 3)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private var maxRadius: Float { Float((metrics?.size.width ?? 400) * 0.07) }

    // MARK: Turning

    private func begin(_ direction: PageTurn.Direction, at point: CGPoint) {
        guard let metrics else { return }
        let blocked = neighbour(direction == .forward ? step : -step) == nil
        turn = PageTurn(direction: direction, single: !metrics.spread,
                        width: Float(metrics.size.width), touch: book(point), blocked: blocked)
        startLink()
    }

    private func finish(_ outcome: PageTurn.Outcome) {
        guard let direction = turn?.direction else { return }
        turn = nil
        stopLink()
        if outcome == .turned, let next = neighbour(direction == .forward ? step : -step) { show(next) } else { setNeedsDisplay() }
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
        let spine = metrics?.spread == true ? bounds.width / 2 : 0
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
        guard let next = neighbour(direction == .forward ? step : -step) else { return false }
        fade { self.show(next) }
        return true
    }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        let moved = switch direction {
        case .left, .next: jump(.forward)
        case .right, .previous: jump(.backward)
        default: false
        }
        if moved { UIAccessibility.post(notification: .pageScrolled, argument: "\(books[page.book].name), pagina \(page.page + 1)") }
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
        if defaults.object(forKey: "page") != nil, let layout = layout(page.book) {
            show(PageID(book: page.book, page: min(max(0, defaults.integer(forKey: "page")), layout.pageCount - 1)))
        }
        guard let parts = defaults.string(forKey: "pose")?.split(separator: ","), parts.count == 5 else { return }
        let v = parts.dropFirst().compactMap { Double($0) }
        begin(parts[0] == "forward" ? .forward : .backward, at: CGPoint(x: v[0], y: v[1]))
        turn?.drag(to: book(CGPoint(x: v[2], y: v[3])))
    }
    #endif
}
