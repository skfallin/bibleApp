import MetalKit
import SwiftUI

/// Finds the real book, which lies under the pages of the first run.
final class BookRef { weak var view: BookView? }

/// Pages made of ordinary controls that turn like those of the book. After the last one comes the book itself.
struct FlipBook: UIViewControllerRepresentable {
    @Binding var step: Int
    let count: Int
    let page: (Int) -> AnyView
    let book: BookRef
    let finish: () -> Void

    func makeUIViewController(context: Context) -> FlipController {
        let controller = FlipController(step: step)
        update(controller)
        return controller
    }

    func updateUIViewController(_ controller: FlipController, context: Context) { update(controller) }

    private func update(_ controller: FlipController) {
        controller.count = count
        controller.page = page
        controller.beyond = { [book] in book.view?.visiblePages() ?? [] }
        controller.changed = { step = $0 }
        controller.finish = finish
        controller.follow(step)
    }
}

/// At rest the page on top is live and the paper under it is Metal's.
/// While a sheet is in the air Metal comes to the front and draws pictures of both pages.
final class FlipController: UIViewController, MTKViewDelegate, UIGestureRecognizerDelegate {
    var count = 0
    var page: (Int) -> AnyView = { _ in AnyView(EmptyView()) }
    var beyond: () -> [MTLTexture] = { [] }
    var changed: (Int) -> Void = { _ in }
    var finish: () -> Void = {}

    private var shown: Int
    private let renderer = FoldRenderer()
    private lazy var metal = MTKView(frame: .zero, device: renderer.device)
    private let host = UIHostingController(rootView: AnyView(EmptyView()))
    private var turn: PageTurn?
    private var origin = 0
    private var target = 0
    /// By distance from the first page in sight, as in the book.
    private var pictures: [Int: MTLTexture] = [:]
    private lazy var paper = renderer.texture(CGSize(width: 1, height: 1), scale: 1) {
        BookLayout.paper.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    private var inStep = false
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0
    private var size = CGSize.zero

    init(step: Int) {
        shown = step
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var spread: Bool { BookView.isSpread(size) }
    private var pageSize: CGSize { CGSize(width: spread ? size.width / 2 : size.width, height: size.height) }

    override func viewDidLoad() {
        super.viewDidLoad()
        renderer.prepare(metal)
        metal.delegate = self
        // Touches go through to the next page, already live underneath: nobody has to wait for the paper.
        metal.isUserInteractionEnabled = false
        host.view.backgroundColor = .clear
        // The rest of the safe area is passed in; the keyboard is the pages' own business.
        host.safeAreaRegions = .keyboard
        addChild(host)
        view.addSubview(metal)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan))
        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
        NotificationCenter.default.addObserver(self, selector: #selector(redraw), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.size != size else { return }
        // Folding the phone changes the pages: a sheet in the air lies down first.
        land()
        size = view.bounds.size
        metal.frame = view.bounds
        host.view.frame = view.bounds
        metal.setNeedsDisplay()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stop()
    }

    @objc private func redraw() { metal.setNeedsDisplay() }

    /// Goes to the step the buttons ask for, or refreshes the one in sight.
    func follow(_ step: Int) {
        guard step != shown else {
            if turn == nil { host.rootView = content(shown) }
            return
        }
        land()
        guard step != shown else { return }
        if UIAccessibility.isReduceMotionEnabled || size == .zero { return fade(to: step) }
        let forward = step > shown
        let w = Float(pageSize.width), h = Float(size.height)
        // As if a finger had lifted the outer edge, low down.
        begin(to: step, touch: SIMD2(forward || !spread ? w * 0.97 : -w * 0.97, h * 0.7))
        turn?.release(velocity: SIMD2(forward ? -900 : 900, -260))
        settle()
    }

    /// Three fingers with VoiceOver, as in the book. The last page is turned by its answer.
    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        let step = switch direction {
        case .left, .next: shown + 1
        case .right, .previous: shown - 1
        default: -1
        }
        guard (0..<count).contains(step) else { return false }
        changed(step)
        return true
    }

    private func content(_ step: Int) -> AnyView { step < count ? page(step) : AnyView(Color.clear) }

    private func fade(to step: Int) {
        shown = step
        view.endEditing(true)
        if step == count {
            UIView.animate(withDuration: 0.25) { self.view.alpha = 0 } completion: { _ in self.finish() }
            return
        }
        UIView.transition(with: host.view, duration: 0.25, options: .transitionCrossDissolve) {
            self.host.rootView = self.content(step)
            self.host.view.layoutIfNeeded()
        }
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    // MARK: Turning

    private func begin(to step: Int, touch: SIMD2<Float>) {
        origin = shown
        target = step
        let forward = step > shown
        let blocked = step < 0
        let first = forward ? (spread ? 2 : 1) : (spread ? -2 : -1)
        pictures = [:]
        keep(snapshot(updated: false), from: 0)
        turn = PageTurn(direction: forward ? .forward : .backward, single: !spread, width: Float(pageSize.width),
                        touch: touch, blocked: blocked)
        // The picture takes the place of the page in the same frame.
        view.bringSubviewToFront(metal)
        inStep = true
        metal.draw()
        inStep = false
        view.endEditing(true)
        host.view.isUserInteractionEnabled = false
        if step == count {
            for (i, texture) in beyond().enumerated() { pictures[first + i] = texture }
        }
        if !blocked, step < count {
            UIView.performWithoutAnimation {
                // The keyboard is on its way down: the next page is laid out as if it had gone.
                host.safeAreaRegions = []
                host.rootView = content(step)
                host.view.layoutIfNeeded()
            }
            keep(snapshot(updated: true), from: first)
        }
        lastTick = 0
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func snapshot(updated: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat(for: traitCollection)
        format.preferredRange = .standard
        // The page has no paper of its own, and taking its picture wipes whatever is behind.
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: updated)
        }
    }

    private func keep(_ image: UIImage, from first: Int) {
        for i in 0..<(spread ? 2 : 1) {
            pictures[first + i] = renderer.texture(pageSize, scale: metal.contentScaleFactor) {
                BookLayout.paper.setFill()
                UIRectFill(CGRect(origin: .zero, size: pageSize))
                image.draw(at: CGPoint(x: -CGFloat(i) * pageSize.width, y: 0))
            }
        }
    }

    /// Once let go, the step is the one the sheet is falling towards.
    private func settle() {
        guard let turn else { return }
        shown = turn.isCommitted ? target : origin
        host.view.isUserInteractionEnabled = turn.isCommitted && shown < count
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = lastTick == 0 ? 0 : min(link.targetTimestamp - lastTick, 1.0 / 30)
        lastTick = link.targetTimestamp
        if turn?.step(Float(dt)) != nil { land() } else { metal.draw() }
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    /// Lays the sheet down where it was going.
    private func land() {
        guard let turn else { return }
        stop()
        self.turn = nil
        if turn.isDragging { shown = origin }
        // The book underneath is the same picture: taking these pages away shows no change.
        if shown == count { return finish() }
        if shown == origin { host.rootView = content(shown) }
        host.safeAreaRegions = .keyboard
        host.view.isUserInteractionEnabled = true
        host.view.layoutIfNeeded()
        pictures = [:]
        view.bringSubviewToFront(host.view)
        inStep = true
        metal.draw()
        inStep = false
        if shown != origin { UIAccessibility.post(notification: .screenChanged, argument: nil) }
    }

    // MARK: Finger

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let pan = recognizer as? UIPanGestureRecognizer, !UIAccessibility.isReduceMotionEnabled, size != .zero else { return false }
        let v = pan.velocity(in: view)
        return abs(v.x) > abs(v.y) * 1.2
    }

    @objc private func pan(_ pan: UIPanGestureRecognizer) {
        let spine = spread ? size.width / 2 : 0
        let point = pan.location(in: view)
        let touch = SIMD2(Float(point.x - spine), Float(point.y))
        let v = pan.velocity(in: view)
        switch pan.state {
        case .began:
            if turn?.isLanding == true { land() }
            if shown == count { return }
            if turn != nil {
                turn?.regrab(at: touch)
                host.view.isUserInteractionEnabled = false
            } else {
                let moved = pan.translation(in: view)
                begin(to: shown + (v.x < 0 ? 1 : -1), touch: touch - SIMD2(Float(moved.x), Float(moved.y)))
                turn?.drag(to: touch)
            }
        case .changed:
            turn?.drag(to: touch)
        case .ended, .cancelled, .failed:
            guard turn?.isDragging == true else { return }
            turn?.release(velocity: pan.state == .ended ? SIMD2(Float(v.x), Float(v.y)) : .zero)
            settle()
            changed(shown)
        default: break
        }
    }

    // MARK: Drawing

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard size != .zero else { return }
        renderer.draw(in: view, page: pageSize, spread: spread, turn: turn, inStep: inStep) {
            $0.flatMap { pictures[$0] } ?? paper
        }
    }
}
