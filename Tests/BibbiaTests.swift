import simd
import Testing
import UIKit
@testable import Bibbia

let john = Book.new[3]

/// A reader that leaves the app's own settings alone.
func reader(_ book: String = "JOH", _ verse: Int = 1001) -> Reader {
    let reader = Reader(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    reader.place = Place(book: book, verse: verse)
    return reader
}

func scratch() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }
func scratchMarks() -> Marks { Marks(file: .temporaryDirectory.appending(path: "\(UUID().uuidString)/Marks.json")) }

struct BookTextTests {
    @Test func pagesCoverTheWholeBookOnce() {
        let text = BookText.load(john, .riveduta)
        for (width, spread) in [(475.5, true), (466.0, false)] {
            let layout = BookLayout(text: text, title: "Giovanni", metrics: PageMetrics(
                size: CGSize(width: width, height: 669), spread: spread, top: 54, bottom: 50, inner: 34, outer: 34))
            var next = 0
            for p in 0..<layout.pageCount {
                #expect(layout.firstCharacter(of: p) == next)
                #expect(layout.page(containing: next) == p)
                next = NSMaxRange(layout.range(of: p))
            }
            #expect(next == text.length)
            #expect(layout.pageCount > 20)
        }
    }

    @Test func verseNumbersStayWithTheirVerse() {
        let text = BookText.load(john, .riveduta)
        let layout = BookLayout(text: text, title: "Giovanni", metrics: PageMetrics(
            size: CGSize(width: 475.5, height: 669), spread: true, top: 54, bottom: 50, inner: 34, outer: 84))
        var stranded: [String] = []
        for page in 0..<layout.pageCount {
            let glyphs = layout.manager.glyphRange(for: layout.manager.textContainers[page])
            layout.manager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, _, line, _ in
                let range = layout.manager.characterRange(forGlyphRange: line, actualGlyphRange: nil)
                let words = (text.string as NSString).substring(with: range)
                if !words.hasSuffix("\n"),
                   words.trimmingCharacters(in: .whitespaces).last?.isNumber == true { stranded.append(words) }
            }
        }
        #expect(stranded.isEmpty)
    }
}

struct FoldTests {
    let height: Float = 669, width: Float = 475

    @Test func paperStaysUnderTheFingerAndBoundToTheSpine() throws {
        for startY in stride(from: Float(0), through: height, by: 111) {
            let edge = SIMD2(width, startY)
            for x in stride(from: Float(-900), through: 460, by: 85) {
                for y in stride(from: Float(-500), through: 1200, by: 170) {
                    let finger = Fold.clamp(finger: SIMD2(x, y), edge: edge, height: height, maxRadius: 33)
                    guard let fold = Fold.make(edge: edge, finger: finger, height: height, maxRadius: 33) else { continue }
                    #expect(simd_distance(fold.place(edge), finger) < 1)
                    for end in [SIMD2<Float>(0, 0), SIMD2(0, height)] {
                        #expect(simd_distance(fold.place(end), end) < 1)
                    }
                }
            }
        }
    }

    @Test func reachableFingerIsNotMoved() {
        let p = SIMD2<Float>(120, 300)
        #expect(simd_distance(Fold.clamp(finger: p, edge: SIMD2(width, 330), height: height, maxRadius: 33), p) < 0.1)
    }

    @Test func barelyLiftedSheetFoldsStraight() throws {
        let edge = SIMD2(width, Float(560))
        let held = Fold.clamp(finger: SIMD2(width - 8, 380), edge: edge, height: height, maxRadius: 33)
        let fold = try #require(Fold.make(edge: edge, finger: held, height: height, maxRadius: 33))
        #expect(abs(fold.normal.y) < 0.1)
    }

    /// About to land, a tilted sheet used to show as a wide flat triangle for a frame.
    @Test func aSheetAboutToLandIsNoWiderThanItsCurl() throws {
        for startY in stride(from: Float(0), through: height, by: 60) {
            let edge = SIMD2(width, startY)
            for lift in stride(from: Float(4), through: 44, by: 8) {
                for pull in [Float(-600), -100, 100, 600] {
                    let held = Fold.clamp(finger: SIMD2(width - lift, startY + pull), edge: edge, height: height, maxRadius: 33)
                    let fold = try #require(Fold.make(edge: edge, finger: held, height: height, maxRadius: 33))
                    let lifted = [SIMD2(width, 0), SIMD2(width, height)].map { simd_dot($0 - fold.tangent, fold.normal) }.max()!
                    #expect(lifted < 2.6 * .pi * fold.radius, "\(startY) \(lift) \(pull)")
                }
            }
        }
    }

    /// Pulled hard up or down, the sheet used to crease flat through a corner of the spine.
    @Test func sheetKeepsItsCurveWhenPulledSideways() throws {
        for startY in stride(from: Float(20), through: height, by: 90) {
            let edge = SIMD2(width, startY)
            for x in stride(from: Float(-400), through: 300, by: 50) {
                for y in stride(from: Float(-900), through: 1500, by: 120) {
                    let held = Fold.clamp(finger: SIMD2(x, y), edge: edge, height: height, maxRadius: 33)
                    let fold = try #require(Fold.make(edge: edge, finger: held, height: height, maxRadius: 33))
                    let flat = min(33, simd_distance(edge, held) / .pi, (width + held.x) / .pi)
                    #expect(fold.radius > 0.9 * flat, "\(startY) \(x) \(y)")
                }
            }
        }
    }

    @Test func landsFlat() throws {
        let edge = SIMD2(width, Float(300))
        let fold = try #require(Fold.make(edge: edge, finger: SIMD2(-width, 300), height: height, maxRadius: 33))
        #expect(fold.radius < 0.01)
        #expect(abs(fold.tangent.x) < 0.01)
    }
}

struct PageTurnTests {
    private func make(_ direction: PageTurn.Direction = .forward, single: Bool = false, x: Float = 460,
                      blocked: Bool = false) -> PageTurn {
        PageTurn(direction: direction, single: single, width: 475, touch: SIMD2(x, 300), blocked: blocked)
    }

    private func settle(_ turn: PageTurn) -> PageTurn.Outcome? {
        var turn = turn
        for _ in 0..<600 { if let outcome = turn.step(1.0 / 120) { return outcome } }
        return nil
    }

    @Test func positionDecidesASlowRelease() {
        var turn = make()
        turn.drag(to: SIMD2(-100, 280))
        turn.release(velocity: .zero)
        #expect(settle(turn) == .turned)
        turn = make()
        turn.drag(to: SIMD2(300, 280))
        turn.release(velocity: .zero)
        #expect(settle(turn) == .returned)
    }

    @Test func flickBeatsPosition() {
        var turn = make()
        turn.drag(to: SIMD2(380, 300))
        turn.release(velocity: SIMD2(-900, 0))
        #expect(settle(turn) == .turned)
        turn = make()
        turn.drag(to: SIMD2(-200, 300))
        turn.release(velocity: SIMD2(900, 0))
        #expect(settle(turn) == .returned)
    }

    @Test func goesBackFromTheLeftPageAndInSinglePage() {
        var turn = make(.backward, x: -460)
        turn.drag(to: SIMD2(100, 300))
        turn.release(velocity: .zero)
        #expect(settle(turn) == .turned)
        turn = make(.backward, single: true, x: 30)
        #expect(turn.finger.x == -475)
        turn.drag(to: SIMD2(400, 300))
        turn.release(velocity: .zero)
        #expect(settle(turn) == .turned)
    }

    @Test func catchingAFallingSheetDoesNotMoveIt() {
        var turn = make()
        turn.drag(to: SIMD2(50, 250))
        turn.release(velocity: SIMD2(-600, 40))
        for _ in 0..<8 { _ = turn.step(1.0 / 120) }
        let before = turn.finger
        turn.regrab(at: SIMD2(200, 400))
        turn.drag(to: SIMD2(200, 400))
        #expect(simd_distance(turn.finger, before) < 0.001)
    }

    /// Flicked back hard, the sheet used to shoot past its resting place and crease into a triangle there.
    @Test func neverFliesPastThePage() {
        for direction in [PageTurn.Direction.forward, .backward] {
            for speed in stride(from: Float(-9000), through: 9000, by: 750) {
                var turn = make(direction, x: direction == .forward ? 430 : -430)
                turn.drag(to: SIMD2(direction == .forward ? 380 : -380, 420))
                turn.release(velocity: SIMD2(speed, 500))
                var ended = false
                for _ in 0..<240 where !ended {
                    ended = turn.step(1.0 / 120) != nil
                    #expect(abs(turn.finger.x) <= 475, "\(direction) \(speed)")
                }
                #expect(ended)
            }
        }
    }

    @Test func endsOfTheBookResist() {
        var turn = make(blocked: true)
        turn.drag(to: SIMD2(-460, 300))
        #expect(turn.finger.x > 250)
        turn.release(velocity: SIMD2(-3000, 0))
        #expect(settle(turn) == .returned)
    }
}

final class Finger: UITouch {
    var point: CGPoint, stage = UITouch.Phase.began, time: TimeInterval = 0
    init(_ x: CGFloat, _ y: CGFloat) { point = CGPoint(x: x, y: y) }
    override func location(in view: UIView?) -> CGPoint { point }
    override var phase: UITouch.Phase { stage }
    override var timestamp: TimeInterval { time }
    override func preciseLocation(in view: UIView?) -> CGPoint { point }
    var taps = 1
    override var tapCount: Int { taps }
    var isPencil = false
    override var type: UITouch.TouchType { isPencil ? .pencil : .direct }
    func move(_ x: CGFloat, _ y: CGFloat) { point = CGPoint(x: x, y: y); stage = .moved; time += 0.02 }
}

final class Hand: UIEvent {
    let fingers: Set<UITouch>
    init(_ fingers: Set<UITouch>) { self.fingers = fingers }
    override var allTouches: Set<UITouch>? { fingers }
}

struct BookViewTests {
    private func book() -> BookView {
        let view = BookView(reader: reader(), marks: scratchMarks(), pen: Pen(defaults: scratch()))
        view.frame = CGRect(x: 0, y: 0, width: 951, height: 669)
        view.layoutIfNeeded()
        return view
    }

    @Test func oneFingerTurnsAndTwoDoNot() {
        let view = book(), a = Finger(200, 300), b = Finger(300, 300)
        #expect(view.isMultipleTouchEnabled)
        view.touchesBegan([a], with: Hand([a]))
        a.move(180, 300)
        view.touchesMoved([a], with: Hand([a]))
        #expect(view.turn?.isDragging == true)
        // The second finger makes it a pinch: the sheet goes back where it was.
        view.touchesBegan([b], with: Hand([a, b]))
        #expect(view.turn?.isDragging == false)
        #expect(view.turn?.isCommitted == false)
        a.move(100, 300)
        view.touchesMoved([a], with: Hand([a, b]))
        #expect(view.turn?.isDragging == false)
    }

    @Test func pinchNeverLiftsASheet() {
        let view = book(), a = Finger(200, 300), b = Finger(300, 300)
        view.touchesBegan([a, b], with: Hand([a, b]))
        a.move(100, 300); b.move(400, 300)
        view.touchesMoved([a, b], with: Hand([a, b]))
        #expect(view.turn == nil)
        // One finger left over from the pinch is not a swipe either.
        b.stage = .ended
        view.touchesEnded([b], with: Hand([a, b]))
        a.move(40, 300)
        view.touchesMoved([a], with: Hand([a]))
        #expect(view.turn == nil)
    }

    @Test func leavingTheAppForgetsAFingerStillDown() {
        let view = book(), a = Finger(700, 300)
        view.touchesBegan([a], with: Hand([a]))
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        a.move(600, 300)
        view.touchesMoved([a], with: Hand([a]))
        #expect(view.turn == nil)
    }

    @Test func swipingBackWhileASheetFallsBackTurnsThePageBefore() {
        for wait in [0.02, 0.1] {
            let view = book(), a = Finger(850, 100), b = Finger(500, 100)
            // A sheet lifted forward and flicked back down...
            view.touchesBegan([a], with: Hand([a]))
            a.move(840, 100); view.touchesMoved([a], with: Hand([a]))
            a.move(700, 100); view.touchesMoved([a], with: Hand([a]))
            a.move(780, 100); view.touchesMoved([a], with: Hand([a]))
            a.stage = .ended; view.touchesEnded([a], with: Hand([a]))
            RunLoop.main.run(until: Date() + wait)
            // ...and a second swipe to the right before it has settled.
            view.touchesBegan([b], with: Hand([b]))
            for x in stride(from: 520, through: 900, by: 20) {
                b.move(CGFloat(x), 100); view.touchesMoved([b], with: Hand([b]))
            }
            #expect(view.turn?.direction == .backward)
        }
    }

    @Test func aSwipeThatChangesItsMindTurnsTheOtherWay() {
        let view = book(), a = Finger(500, 300)
        view.touchesBegan([a], with: Hand([a]))
        for x in [490, 480, 520, 560, 600] {
            a.move(CGFloat(x), 300); view.touchesMoved([a], with: Hand([a]))
        }
        #expect(view.turn?.direction == .backward)
    }

    /// iOS keeps a picture of the app as it was when it left the screen.
    @Test func leavingTheAppPutsTheSheetDown() {
        UserDefaults.standard.set("forward,900,560,600,480", forKey: "pose")
        defer { UserDefaults.standard.removeObject(forKey: "pose") }
        let view = BookView(reader: reader(), marks: scratchMarks(), pen: Pen(defaults: scratch()))
        view.frame = CGRect(x: 0, y: 0, width: 951, height: 669)
        view.layoutIfNeeded()
        #expect(view.turn != nil)
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(view.turn == nil)
    }
}
