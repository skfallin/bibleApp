import Foundation
import PaperKit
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
        let sheet = UUID(), later = UUID()
        marks.write(sheet, for: Entry([one]), replacing: [])
        marks.undo()
        #expect(marks.all.count == 1 && marks.all[0].sheets == [sheet])
        marks.change(to: [])
        marks.write(later, for: Entry([one]), replacing: [sheet])
        marks.undo()
        #expect(marks.all.first?.sheets == [later])
        marks.write(nil, for: Entry([one]), replacing: [later])
        #expect(!marks.all[0].isNoted)
    }

    @Test func takingBackAMarkJustDrawnKeepsItsNote() {
        let marks = scratchMarks(), one = mark(3016), sheet = UUID()
        marks.change(to: [one])
        #expect(marks.write(sheet, for: Entry([one]), replacing: []))
        marks.undo()
        #expect(marks.all.map(\.sheets) == [[sheet]] && marks.all.map(\.shape) == [.note])
        // Emptied, it leaves nothing behind at the steps where the mark was not there.
        marks.change(to: [one])
        marks.write(nil, for: Entry([one]), replacing: [sheet])
        marks.undo()
        #expect(marks.all.isEmpty)
    }

    @Test func aMarkThatTakesAnothersPlaceKeepsItsNote() {
        var old = mark(3016, 2)
        old.note = "Nota"
        let new = Recognition.adding(mark(3016, 2), to: [old], words: [])
        #expect(new.count == 1 && new[0].note == "Nota")
    }
}

struct SheetTests {
    @Test func whatCameWhileThePageWasOpenStays() {
        let marks = scratchMarks(), here = UUID(), there = UUID(), new = UUID()
        var one = mark(3016)
        (one.sheets, one.note) = ([here], "Vecchia")
        let open = Entry([one])
        one.sheets = [here, there]
        marks.change(to: [one])
        marks.write(new, for: open, replacing: [here])
        #expect(marks.all[0].sheets == [new, there] && marks.all[0].note == nil)
        marks.receive([])
        marks.write(here, for: open, replacing: [new])
        #expect(marks.all.map(\.sheets) == [[here]] && marks.all[0].shape == .note)
    }

    /// Written, closed and opened again, also under verses of another height and with an older note to bring along.
    @Test func thePageIsFoundAsItWasLeft() async throws {
        let marks = scratchMarks()
        var one = mark(3016)
        one.note = "Scritta a mano"
        marks.change(to: [one])
        let sheet = NoteSheet(entry: Entry([one]), title: "", marks: marks)
        #expect(await sheet.save() && marks.all[0].note == "Scritta a mano", "opened and closed, nothing changes")
        sheet.controller.markup!.insertNewTextbox(attributedText: NSAttributedString(string: "Aggiunta"), frame: CGRect(x: 40, y: sheet.head + 300, width: 200, height: 40))
        #expect(await sheet.save())
        #expect(marks.all[0].note == nil && marks.all[0].sheets?.count == 1)
        let again = NoteSheet(entry: Entry(marks.all), title: "", marks: marks)
        let text = try #require(await again.controller.markup?.indexableContent)
        #expect(text.contains("Scritta a mano") && text.contains("Aggiunta"))
        let foot = sheet.controller.markup!.contentsRenderFrame.maxY - sheet.head
        #expect(abs(again.controller.markup!.contentsRenderFrame.maxY - again.head - foot) < 1)
        let seen = await NoteSheet.preview(marks.all[0].sheets ?? [], width: 300)
        #expect(seen?.image.size.width == 300)
    }

    @Test func aPageThatCannotBeKeptSaysSo() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), file = folder.appending(path: "Marks.json")
        let marks = Marks(file: file), one = mark(3016)
        marks.change(to: [one])
        let sheet = NoteSheet(entry: Entry([one]), title: "", marks: marks)
        sheet.controller.markup!.insertNewTextbox(attributedText: NSAttributedString(string: "Nota"), frame: CGRect(x: 40, y: sheet.head + 20, width: 200, height: 40))
        // A folder with something in it, where the file should go.
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file.appending(path: "x"), withIntermediateDirectories: true)
        // Two at once, as when the app is left while the page closes: neither may say it is safe.
        async let other = sheet.save()
        let first = await sheet.save(), second = await other
        #expect(!first && !second && marks.all == [one])
        try FileManager.default.removeItem(at: file)
        #expect(await sheet.save())
        #expect(marks.all[0].sheets?.count == 1)
    }

    @Test func thePreviewIsTheRightWayUp() async throws {
        var page = PaperMarkup(bounds: CGRect(x: 0, y: 0, width: NoteSheet.width, height: 400))
        page.insert("MMMMMMMMMM", at: CGPoint(x: 40, y: 20))
        page.insert(".", at: CGPoint(x: 40, y: 200))
        let id = try Sheets.keep(await page.dataRepresentation())
        defer { try? FileManager.default.removeItem(at: Sheets.file(id)) }
        let image = try #require(await NoteSheet.preview([id], width: 300)?.image.cgImage)
        let data = try #require(image.dataProvider?.data) as Data
        let half = image.bytesPerRow * image.height / 2
        let ink = [data.prefix(half), data.dropFirst(half)].map { part in part.count { $0 != 0 } }
        #expect(ink[0] > ink[1] * 3 && ink[1] > 0, "\(ink)")
    }

    @Test func onlyPagesNoMarkHasAreSwept() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var one = mark(3016)
        one.sheets = [UUID()]
        for name in [one.sheets![0], UUID()] { try Data().write(to: folder.appending(path: name.uuidString)) }
        Sheets.sweep(keeping: [one], in: folder)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [one.sheets![0].uuidString])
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
        let sheet = UUID()
        marks.write(sheet, for: Entry([one]), replacing: [])
        marks.erase([one.id, two.id])
        #expect(marks.all.map(\.id) == [one.id] && marks.all[0].sheets == [sheet] && !marks.all[0].isDrawn)
        let words = Passage(Entry([marks.all[0]]), width: 340, size: 17).text
        #expect(words.contains("Iddio"))
        marks.undo()
        #expect(marks.all.map(\.shape) == [.underline, .underline] && marks.all[0].sheets == [sheet])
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
        let passage = Passage(Entry([late]), width: 340, size: 17)
        let words = BookText.verses(Book.old.first { $0.code == "EST" }!, .riveduta)[7][8].split(separator: " ")
        #expect(passage.text.contains(words[60]) && passage.text.count < 300)
        #expect(passage.image.size.height < 17 * 1.6 * 6.5)
    }
}

struct EntryTests {
    @Test func whatIsOnTheSameVerseIsOnePassage() {
        var line = Mark(version: .riveduta, book: "JOH", start: Spot(verse: 2017, word: 0), end: Spot(verse: 2017, word: 12), shape: .underline, ink: .red)
        let ring = mark(2017, 8, .circle), page = mark(2017, 0, .page), next = mark(2018), other = mark(2017, 0, .underline, .diodati)
        line.date = .distantPast
        let entries = Entry.all([ring, next, page, line, other])
        #expect(entries.count == 4)
        #expect(entries.contains { Set($0.marks.map(\.id)) == [line.id, ring.id] && $0.id == line.id && $0.kind == "Sottolineato, Cerchiato" })
        // A mark over both verses makes them one.
        let long = Mark(version: .riveduta, book: "JOH", start: Spot(verse: 2017, word: 3), end: Spot(verse: 2018, word: 2), shape: .highlight, ink: .red)
        let whole = Entry.all([next, ring, long, line])
        #expect(whole.count == 1 && whole[0].span.verses == "2,17-18" && whole[0].id == line.id)
    }

    @Test func thePassagesGoByBookOrByDay() {
        func mark(_ book: String, _ verse: Int, _ date: Date) -> Mark {
            Mark(version: .riveduta, book: book, start: Spot(verse: verse, word: 0), end: Spot(verse: verse, word: 3), shape: .underline, ink: .red, date: date)
        }
        let now = Calendar.current.startOfDay(for: .now).addingTimeInterval(43_200), before = now.addingTimeInterval(-86_400 * 10)
        // Genesis has two marks on one verse: the later one counts.
        let marks = [mark("JOH", 3016, before), mark("GEN", 1001, before.addingTimeInterval(-60)), mark("GEN", 1001, now),
                     mark("GEN", 2001, before.addingTimeInterval(60))]
        func rows(_ order: Shelf.Order) -> [[String]] {
            Shelf.all(marks, by: order).map { $0.entries.map { "\($0.book.code) \($0.entry.span.verses)" } }
        }
        #expect(rows(.bible) == [["GEN 1,1", "GEN 2,1"], ["JOH 3,16"]])
        #expect(rows(.latest) == [["GEN 1,1"], ["GEN 2,1", "JOH 3,16"]])
        #expect(rows(.earliest) == [["JOH 3,16", "GEN 2,1"], ["GEN 1,1"]])
        #expect(Shelf.all(marks, by: .latest).first?.name == "Oggi")
    }

    @Test func thePassageHasOneNote() {
        let first = UUID(), second = UUID(), both = UUID()
        let marks = scratchMarks(), one = mark(2017)
        var two = mark(2017, 5, .circle)
        two.date = one.date.addingTimeInterval(1)
        marks.change(to: [one, two])
        marks.write(first, for: Entry([one]), replacing: [])
        marks.write(second, for: Entry([two]), replacing: [])
        #expect(Entry(marks.all).sheets == [first, second])
        marks.write(both, for: Entry(marks.all), replacing: [first, second])
        #expect(marks.all.map(\.sheets) == [[both], nil])
        // The mark that holds it is erased: the passage still has it.
        marks.erase([one.id])
        #expect(Entry.all(marks.all).map(\.sheets) == [[both]])
        marks.remove(Set(marks.all.map(\.id)))
        #expect(marks.all.isEmpty && marks.removals == 1)
        marks.undo()
        #expect(marks.all.count == 2)
    }

    @Test func everyMarkOfThePassageIsSeen() {
        let first = mark(8009, 2, .underline, book: "EST"), late = mark(8009, 60, .circle, book: "EST")
        let words = BookText.verses(Book.old.first { $0.code == "EST" }!, .riveduta)[7][8].split(separator: " ")
        let text = Passage(Entry([first, late]), width: 340, size: 17).text
        #expect(text.contains(words[2]) && text.contains(words[60]), "\(words[2]) \(words[60]) in \(text)")
    }

    @Test func aReminderOutlivesTheMarkItWasSetOn() {
        let ring = mark(2017, 8, .circle), line = mark(2017)
        #expect(Entry([line]).holds(ring) && !Entry([mark(2018)]).holds(ring) && !Entry([mark(2017, 0, .page)]).holds(ring))
    }
}
