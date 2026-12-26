import simd
import Testing
import UIKit
@testable import Bibbia

struct BookTextTests {
    @Test func removesOnlyNumberingNotes() {
        #expect(BookText.clean("(H26-34) Esse furon cagione") == "Esse furon cagione")
        #expect(BookText.clean("fra me e te. (H24-1) Poi Davide") == "fra me e te. Poi Davide")
        #expect(BookText.clean("Rabbì (che, interpretato, vuol dire: Maestro)") == "Rabbì (che, interpretato, vuol dire: Maestro)")
    }

    @Test func pagesCoverTheWholeBookOnce() throws {
        let text = try BookText.load(name: "Giovanni", resource: "riv-43")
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

    @Test func verseNumbersStayWithTheirVerse() throws {
        let text = try BookText.load(name: "Giovanni", resource: "riv-43")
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
                    let finger = Fold.clamp(finger: SIMD2(x, y), edge: edge, height: height)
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
        #expect(simd_distance(Fold.clamp(finger: p, edge: SIMD2(width, 330), height: height), p) < 0.1)
    }

    @Test func barelyLiftedSheetFoldsStraight() throws {
        let edge = SIMD2(width, Float(560))
        let held = Fold.clamp(finger: SIMD2(width - 8, 380), edge: edge, height: height)
        let fold = try #require(Fold.make(edge: edge, finger: held, height: height, maxRadius: 33))
        #expect(abs(fold.normal.y) < 0.1)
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

    @Test func endsOfTheBookResist() {
        var turn = make(blocked: true)
        turn.drag(to: SIMD2(-460, 300))
        #expect(turn.finger.x > 250)
        turn.release(velocity: SIMD2(-3000, 0))
        #expect(settle(turn) == .returned)
    }
}

struct BookViewTests {
    /// iOS keeps a picture of the app as it was when it left the screen.
    @Test func leavingTheAppPutsTheSheetDown() {
        UserDefaults.standard.set("forward,900,560,600,480", forKey: "pose")
        defer { UserDefaults.standard.removeObject(forKey: "pose") }
        let text = NSAttributedString(string: String(repeating: "Nel principio era la Parola. ", count: 400))
        let view = BookView(text: text, title: "Giovanni")
        view.frame = CGRect(x: 0, y: 0, width: 951, height: 669)
        view.layoutIfNeeded()
        #expect(view.turn != nil)
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(view.turn == nil)
    }
}
