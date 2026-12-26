import Foundation
import Testing
import UIKit
@testable import Bibbia

private func mark(_ verse: Int, _ word: Int = 0, _ shape: Mark.Shape = .underline, _ version: Version = .riveduta, book: String = "JOH") -> Mark {
    Mark(version: version, book: book, start: Spot(verse: verse, word: word), end: Spot(verse: verse, word: word + 1), shape: shape, ink: .red)
}

struct NoteTests {
    @Test func marksWithoutNotesAreStillRead() throws {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        let old = """
        [{"id":"\(UUID().uuidString)","version":"riv","book":"JOH","start":{"verse":3016,"word":2},\
        "end":{"verse":3016,"word":4},"shape":"circle","ink":"red","strokes":[],"date":0}]
        """
        try Data(old.utf8).write(to: file)
        #expect(Marks(file: file).all.map(\.note) == [nil])
    }

    @Test func takingAStepBackKeepsTheNote() {
        let marks = scratchMarks(), one = mark(3016), two = mark(3017)
        marks.change(to: [one])
        marks.change(to: [one, two])
        marks.write("  Da ricordare\n", on: one.id)
        marks.undo()
        #expect(marks.all.count == 1 && marks.all[0].note == "Da ricordare")
        marks.change(to: [])
        marks.write("Anche dopo", on: one.id)
        marks.undo()
        #expect(marks.all.first?.note == "Anche dopo")
        marks.write(" ", on: one.id)
        #expect(marks.all[0].note == nil)
    }

    @Test func aMarkThatTakesAnothersPlaceKeepsItsNote() {
        var old = mark(3016, 2)
        old.note = "Nota"
        let new = Recognition.adding(mark(3016, 2), to: [old], words: [])
        #expect(new.count == 1 && new[0].note == "Nota")
    }
}

struct RemovingTests {
    @Test func everyRemovalCanBeTakenBack() {
        let marks = scratchMarks(), three = [mark(3016), mark(3017), mark(3018)]
        marks.change(to: three)
        for one in three { marks.remove([one.id]) }
        marks.remove([three[0].id])
        #expect(marks.all.isEmpty && marks.removals == 3)
        for _ in three { marks.undo() }
        #expect(marks.all == three && marks.removals == 0)
        marks.remove([three[0].id])
        marks.change(to: [])
        #expect(marks.removals == 0)
    }

    @Test func theEraserLeavesTheNote() {
        let marks = scratchMarks(), one = mark(3016), two = mark(3017)
        marks.change(to: [one, two])
        marks.write("Nota", on: one.id)
        marks.erase([one.id, two.id])
        #expect(marks.all.map(\.id) == [one.id] && marks.all[0].note == "Nota" && !marks.all[0].isDrawn)
        let words = Passage(marks.all[0], width: 340, size: 17).text
        #expect(words.contains("Iddio"))
        marks.undo()
        #expect(marks.all.map(\.shape) == [.underline, .underline] && marks.all[0].note == "Nota")
    }
}

struct ReturningTests {
    @Test(arguments: [Version.riveduta, .diodati]) func everyWordIsFoundAgain(_ version: Version) {
        let layout = BookLayout(text: BookText.load(john, version), title: "", metrics: PageMetrics(
            size: CGSize(width: 475.5, height: 669), spread: true, top: 54, bottom: 50, inner: 34, outer: 84))
        let verses = BookText.verses(john, version)
        for page in [0, 9, 30] {
            for word in layout.words(on: page) {
                let character = layout.character(of: word.spot.verse, offset: BookText.offset(of: word.spot, in: verses, version))
                let found = layout.page(containing: character)
                // A word cut by the end of the page begins on the one before.
                #expect(found == page || found == page - 1 && word == layout.words(on: page).first, "\(word.spot)")
                let text = layout.text(of: found) as NSString, i = character - layout.firstCharacter(of: found)
                #expect(i == 0 || CharacterSet.whitespacesAndNewlines.contains(UnicodeScalar(text.character(at: i - 1))!), "\(word.spot)")
            }
        }
    }

    @Test func staysInTheOpenVersionWhenItCan() {
        let reader = reader()
        reader.open(mark(2001, 0, .underline, .diodati, book: "JON"))
        #expect(reader.version == .riveduta && reader.place == Place(book: "JON", verse: 1017))
        reader.open(mark(1003, 0, .underline, .libera, book: "TOB"))
        #expect(reader.version == .libera && reader.place.book == "TOB" && reader.place.verse == 1003)
        reader.version = .riveduta
        reader.open(mark(14026, 10))
        #expect(reader.place.verse == 14026 && reader.place.offset > 10)
    }

    @Test func theBookSaysWhichVersesBeginOnThePages() {
        let marks = scratchMarks(), reader = reader("JOH", 14020), pen = Pen(defaults: scratch())
        let view = BookView(reader: reader, marks: marks, pen: pen)
        view.frame = CGRect(x: 0, y: 0, width: 951, height: 669)
        view.layoutIfNeeded()
        let visible = reader.visible
        #expect(visible?.contains(14020) == true && visible!.count < 1000)
        marks.change(to: [mark(visible!.lowerBound, 0, .page)])
        view.follow()
        #expect(reader.visible == visible)
    }
}

struct PassageTests {
    @Test func aSavedPageIsNeitherDrawnNorErased() {
        let word = Word(spot: Spot(verse: 3016, word: 0), rect: CGRect(x: 0, y: 0, width: 40, height: 18), baseline: 14, size: 18)
        #expect(MarkDrawing.path(mark(3016, 0, .page), words: [word], width: 400).isEmpty)
        #expect(!MarkDrawing.touches(mark(3016, 0, .page), CGPoint(x: 20, y: 9), words: [word], width: 400))
    }

    @Test func thePieceShownHoldsTheMark() {
        // Late in the longest verse of the Bible.
        let late = Mark(version: .riveduta, book: "EST", start: Spot(verse: 8009, word: 60), end: Spot(verse: 8009, word: 61), shape: .circle, ink: .red)
        let passage = Passage(late, width: 340, size: 17)
        let words = BookText.verses(Book.old.first { $0.code == "EST" }!, .riveduta)[7][8].split(separator: " ")
        #expect(passage.text.contains(words[60]) && passage.text.count < 300)
        #expect(passage.image.size.height < 17 * 1.6 * 6.5)
    }
}
