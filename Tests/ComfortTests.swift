import Testing
import UIKit
@testable import Bibbia

/// Changing how the book looks never loses the place.
struct ComfortTests {
    private func book(_ reader: Reader, _ size: CGSize = CGSize(width: 440, height: 720)) -> BookView {
        let view = BookView(reader: reader, marks: scratchMarks(), pen: Pen(defaults: scratch()))
        view.frame = CGRect(origin: .zero, size: size)
        view.layoutIfNeeded()
        return view
    }

    private func follow(_ view: BookView) async throws {
        view.follow()
        let label = view.accessibilityLabel
        for _ in 0..<150 where view.accessibilityLabel == label { try await Task.sleep(for: .milliseconds(20)) }
    }

    @Test(arguments: [CGSize(width: 951, height: 669), CGSize(width: 440, height: 720)])
    func anotherVersionKeepsWhatWasBeingRead(size: CGSize) async throws {
        let reader = reader("JOH", 1001)
        let view = book(reader, size)
        var lost: [Int] = []
        for _ in 0..<12 {
            _ = view.accessibilityScroll(.next)
            let page = view.page, seen = try #require(reader.visible)
            for version in [Version.diodati, .riveduta] {
                reader.version = version
                try await follow(view)
                let now = try #require(reader.visible)
                // Within a chapter the verses can be counted.
                let middle = (seen.lowerBound + seen.upperBound) / 2
                if seen.lowerBound / 1000 == seen.upperBound / 1000, !now.contains(middle) { lost.append(middle) }
            }
            #expect(view.page == page)
        }
        #expect(lost.isEmpty)
    }

    @Test func lookIsRemembered() {
        let defaults = scratch()
        let reader = Reader(defaults: defaults)
        #expect(reader.look == Look())
        reader.typeface = .georgia
        reader.leading = .wide
        reader.paper = .sepia
        reader.jesus = .blue
        reader.appearance = .dark
        #expect(reader.paper == .night)
        reader.paper = .slate
        reader.zoom = 1.5
        reader.stop = Stop(version: .riveduta, book: "JOH", verse: 3016)
        let again = Reader(defaults: defaults)
        #expect(again.look == Look(typeface: .georgia, leading: .wide, paper: .slate, jesus: .blue))
        #expect(again.zoom == 1.5)
        #expect(again.stop == reader.stop)
        again.appearance = .system
        #expect(again.paper == .sepia)
        again.systemIsDark = true
        #expect(again.paper == .slate)
    }

    @Test(arguments: Typeface.allCases) func fontsExist(face: Typeface) {
        for name in [face.roman, face.italic, face.bold] { #expect(UIFont(name: name, size: 18)?.fontName == name) }
    }

    @Test(arguments: Paper.allCases) func lettersCanBeRead(paper: Paper) {
        func light(_ colour: UIColor) -> Double {
            var (r, g, b): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
            colour.getRed(&r, green: &g, blue: &b, alpha: nil)
            let l = [r, g, b].map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
        }
        func contrast(_ a: UIColor, _ b: UIColor) -> Double {
            (max(light(a), light(b)) + 0.05) / (min(light(a), light(b)) + 0.05)
        }
        for under in [paper.page, paper.card] {
            #expect(contrast(paper.ink, under) > 7)
            #expect(contrast(paper.accent, under) > 4.5)
        }
        for ink in Ink.allCases { #expect(contrast(paper.ink, ink.felt(on: paper)) > 4.5) }
    }

    @Test func twoTapsBringTheWholePageBack() async throws {
        let reader = reader("JOH", 3001)
        reader.zoom = 1.5
        let view = book(reader)
        #expect(view.zoom.scale == 1.5)
        for taps in 1...2 {
            let finger = Finger(200, 300)
            finger.taps = taps
            view.touchesBegan([finger], with: Hand([finger]))
            view.touchesEnded([finger], with: Hand([finger]))
            #expect(reader.zoom == (taps == 1 ? 1.5 : 1))
        }
        for _ in 0..<100 where view.zoom != Zoom() { try await Task.sleep(for: .milliseconds(20)) }
        #expect(view.zoom == Zoom())
    }

    @Test func aTapOrAStillThumbMarksNothing() async throws {
        let reader = reader("JOH", 3001)
        let view = book(reader), page = view.page
        for (x, wait) in [(200.0, 0), (200, 600), (4, 600)] {
            let finger = Finger(x, 300)
            view.touchesBegan([finger], with: Hand([finger]))
            try await Task.sleep(for: .milliseconds(wait))
            view.touchesEnded([finger], with: Hand([finger]))
        }
        #expect(reader.stop == nil)
        #expect(view.page == page)
    }

    /// The page shrinks for the study, changes version and grows back around the same verse.
    @Test func theStudiedVerseStaysInSight() async throws {
        let reader = reader("PSA", 51001), study = Study()
        let view = book(reader)
        view.study = study
        view.onStudy = { if let stop = $0 { study.open(stop) } else { study.close() } }
        let last = try #require(reader.visible?.upperBound)
        let action = try #require(view.accessibilityCustomActions?.last { $0.name.hasPrefix("Studia") })
        _ = action.actionHandler?(action)
        let stop = try #require(study.shown)
        #expect(stop.verse(in: .riveduta) == last)
        func isInSight() -> Bool {
            stop.verse(in: reader.version).map { reader.place.book == "PSA" && reader.visible?.contains($0) == true } ?? false
        }
        view.frame.size.height = 360
        view.layoutIfNeeded()
        #expect(isInSight())
        for version in [Version.diodati, .riveduta] {
            reader.version = version
            try await follow(view)
            #expect(isInSight())
        }
        study.close()
        view.frame.size.height = 720
        view.layoutIfNeeded()
        #expect(isInSight() && study.shown == stop)
    }

    /// Through VoiceOver, the same choice the tag offers.
    @Test func theStopLeadsBackInEveryVersion() throws {
        let reader = reader("JOH", 3016)
        let view = book(reader)
        let mark = try #require(view.accessibilityCustomActions?.first { $0.name == "Segna qui: 3,16" })
        _ = mark.actionHandler?(mark)
        #expect(reader.stop == Stop(version: .riveduta, book: "JOH", verse: 3016))
        view.follow()
        #expect(view.accessibilityValue?.contains("Sei arrivato a 3,16") == true)
        let layout = try #require(view.layout(view.page.book))
        for verse in [3001, 3016] {
            let pages = (0..<layout.pageCount).filter { layout.number(of: verse, on: $0) != nil }
            #expect(pages == [layout.page(containing: layout.character(of: verse, offset: 0))])
        }
        reader.version = .diodati
        reader.place = Place(book: "GEN", verse: 1001)
        reader.open(try #require(reader.stop))
        #expect(reader.version == .diodati)
        #expect(reader.place == Place(book: "JOH", verse: 3016))
    }
}
