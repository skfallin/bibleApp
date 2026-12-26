import Foundation
import UIKit

/// What the hand is holding.
@Observable final class Pen {
    @ObservationIgnored private let defaults: UserDefaults
    var isOn = false
    var tool = Tool.pen
    private var inks: [Tool: Ink] = [.pen: .red, .highlighter: .yellow]
    /// The colour of the tool in hand; the eraser has none and shows the pen's.
    var ink: Ink {
        get { ink(of: tool) }
        set { inks[tool] = newValue }
    }
    func ink(of tool: Tool) -> Ink { inks[tool] ?? inks[.pen]! }
    /// Only Apple Pencil draws and fingers keep turning the pages.
    var pencilOnly: Bool {
        didSet {
            defaults.set(pencilOnly, forKey: "pencilOnly")
            hasPencil = true
        }
    }
    /// The choice between finger and Pencil makes sense only to who has one.
    private(set) var hasPencil: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        pencilOnly = defaults.bool(forKey: "pencilOnly")
        hasPencil = defaults.object(forKey: "pencilOnly") != nil
    }

    /// Pencil on the page needs no button. The first time, it also takes the drawing from the fingers;
    /// who gives it back to them later has chosen so.
    func pencilTouched() {
        if !hasPencil { pencilOnly = true }
        if !isOn { isOn = true }
    }
}

/// A stroke while it is being drawn, in the coordinates of the page it began on.
struct Stroke {
    static let reach: CGFloat = 9

    let touch: UITouch
    let page: PageID
    /// Where that page begins on the open book.
    let left: CGFloat
    let width: CGFloat
    let words: [Word]
    let began: TimeInterval
    var points: [CGPoint] = []
    var erased: Set<UUID> = []

    var isPencil: Bool { touch.type == .pencil }

    /// Finer movements than this are the hand trembling. True when the point counts.
    mutating func add(_ p: CGPoint) -> Bool {
        let p = CGPoint(x: min(max(p.x - left, 0), width), y: p.y)
        if let last = points.last, hypot(last.x - p.x, last.y - p.y) < 0.8 { return false }
        points.append(p)
        return true
    }
}

/// The ink that is still wet: follows the hand above the page until the mark takes its place.
extension CAShapeLayer {
    func draw(_ stroke: Stroke, ahead: [CGPoint], tool: Tool, ink: Ink, zoom: Zoom) {
        let size = stroke.words.first?.size ?? 18
        let path: UIBezierPath
        if tool == .eraser {
            let p = stroke.points.last ?? .zero, r = Stroke.reach / zoom.scale
            path = UIBezierPath(ovalIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        } else {
            path = MarkDrawing.smooth(stroke.points + ahead.map { CGPoint(x: $0.x - stroke.left, y: $0.y) })
        }
        path.apply(CGAffineTransform(a: zoom.scale, b: 0, c: 0, d: zoom.scale,
                                     tx: (stroke.left - zoom.origin.x) * zoom.scale, ty: -zoom.origin.y * zoom.scale))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeAllAnimations()
        opacity = tool == .highlighter ? 0.6 : 1
        fillColor = tool == .eraser ? BookText.ink.withAlphaComponent(0.08).cgColor : nil
        strokeColor = switch tool {
        case .pen: ink.colour.cgColor
        case .highlighter: ink.felt.cgColor
        case .eraser: BookText.ink.withAlphaComponent(0.35).cgColor
        }
        lineWidth = switch tool {
        case .pen: size * MarkDrawing.lineWidth * zoom.scale
        case .highlighter: size * MarkDrawing.feltHeight * zoom.scale
        case .eraser: 1
        }
        lineCap = .round
        lineJoin = .round
        self.path = path.cgPath
        CATransaction.commit()
    }

    func dry() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        opacity = 0
        CATransaction.commit()
    }
}
