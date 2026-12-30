import CoreGraphics
import Foundation
import Observation

/// A word of the Bible, whatever the font or the page. Verse is chapter * 1000 + verse.
nonisolated struct Spot: Codable, Hashable, Comparable, Sendable {
    var verse: Int
    var word: Int

    static func < (a: Spot, b: Spot) -> Bool { (a.verse, a.word) < (b.verse, b.word) }
}

nonisolated enum Ink: String, Codable, CaseIterable, Sendable {
    case black, red, blue, green, yellow
}

/// Something drawn on the words of one version, a page of it kept whole, or a note whose drawing was erased.
nonisolated struct Mark: Codable, Identifiable, Equatable, Sendable {
    enum Shape: String, Codable, Sendable { case underline, circle, highlight, free, page, note }
    enum Side: String, Codable, Sendable { case left, right, over }

    var id = UUID()
    var version: Version
    var book: String
    var start: Spot
    var end: Spot
    var shape: Shape
    var ink: Ink
    /// Free drawings only: strokes measured in font sizes from `Recognition.origin`.
    var strokes: [[CGPoint]] = []
    /// Free drawings only: in a margin or over the words. Nil in those of older builds, which did not say.
    var side: Side?
    var date = Date()
    /// What was written before notes had a page. It goes on the page the next time that is changed.
    var note: String?
    /// The page of notes, see `Sheets`. More than one when two devices each wrote their own: opened, they become one.
    var sheets: [UUID]?

    var isNoted: Bool { note != nil || sheets != nil }

    var kind: String {
        switch shape {
        case .underline: "Sottolineato"
        case .circle: "Cerchiato"
        case .highlight: "Evidenziato"
        case .free: "Disegno"
        case .page: "Pagina"
        case .note: "Nota"
        }
    }
    /// A place the app can work with.
    var isSound: Bool { 0 <= start.verse && start.verse <= end.verse && end.verse < 1_000_000 }
    /// What is left of it with the drawing erased.
    var undrawn: Mark {
        var mark = self
        (mark.shape, mark.strokes) = (shape == .page ? .page : .note, [])
        return mark
    }
    /// Leaves something on the paper.
    var isDrawn: Bool { shape != .page && shape != .note }
    /// Chapter and verses, as in "14,26-27".
    var verses: String { start.verse.reference(to: end.verse) }

    /// Whether it belongs to this verse of a version, its own or another.
    func falls(on verse: Int, in open: Version) -> Bool {
        if version == open { return start.verse...end.verse ~= verse }
        if Numbering.verse(start.verse, book: book, from: version, to: open) == verse { return true }
        guard let there = Numbering.verse(verse, book: book, from: open, to: version) else { return false }
        return start.verse...end.verse ~= there
    }

    /// Whether the two are on the same verse. A page kept whole stands by itself.
    func meets(_ other: Mark) -> Bool {
        shape != .page && other.shape != .page && version == other.version && book == other.book
            && start.verse <= other.end.verse && other.start.verse <= end.verse
    }

    /// How it shows in another version: the words differ, so it takes the whole of its verses among these.
    func echo(on verses: [Int], in open: Version) -> Mark? {
        let here = verses.filter { falls(on: $0, in: open) }
        guard isDrawn, let first = here.first, let last = here.last else { return nil }
        var echo = self
        echo.start = Spot(verse: first, word: 0)
        echo.end = Spot(verse: last, word: .max)
        echo.shape = look
        echo.strokes = []
        return echo
    }

    /// What it looks like in another version: felt tip stays felt tip, the rest is a line.
    private var look: Shape { shape == .highlight ? .highlight : .underline }

    /// The marks made in other versions, as they show on these verses. A verse that already has one like it, made
    /// here or in a third version, does not get a second: the latest shows.
    static func echoes(of marks: [Mark], on verses: [Int], in open: Version) -> [Mark] {
        var covered: [Shape: Set<Int>] = [:]
        for mark in marks where mark.version == open && (mark.shape == .underline || mark.shape == .highlight) {
            covered[mark.look, default: []].formUnion(verses.filter { mark.falls(on: $0, in: open) })
        }
        return marks.filter { $0.version != open && $0.isDrawn }.sorted { $0.date > $1.date }.flatMap { mark in
            let taken = covered[mark.look] ?? []
            covered[mark.look, default: []].formUnion(verses.filter { mark.falls(on: $0, in: open) })
            return verses.split { taken.contains($0) }.compactMap { mark.echo(on: Array($0), in: open) }
        }
    }

    /// What goes with a mark when it is erased: those of other versions hidden under it, which would come up in its place.
    func twins(among marks: [Mark], on verses: [Int], in open: Version) -> [Mark] {
        guard shape == .underline || shape == .highlight else { return [] }
        return marks.filter { mark in
            guard mark.version != open, mark.isDrawn, mark.look == shape else { return false }
            let there = verses.filter { mark.falls(on: $0, in: open) }
            return !there.isEmpty && there.allSatisfy { start.verse...end.verse ~= $0 }
        }
    }

    /// For a mark made on a Bible that is not here. All of its verses, as in an echo.
    var inTheRiveduta: Mark {
        guard let first = Numbering.verse(start.verse, book: book, from: version, to: .riveduta),
              let last = Numbering.verse(end.verse, book: book, from: version, to: .riveduta) else { return self }
        var mark = self
        mark.version = .riveduta
        mark.start = Spot(verse: first, word: 0)
        mark.end = Spot(verse: last, word: .max)
        if isDrawn, shape != .highlight { mark.shape = .underline }
        mark.strokes = []
        return mark
    }
}

/// A row of the bookmark: everything marked on the same verses, a ring and the line under its sentence, is one passage.
nonisolated struct Entry: Identifiable {
    /// The oldest first.
    let marks: [Mark]
    /// The oldest mark, over all the verses.
    let span: Mark

    var id: Mark.ID { span.id }
    /// When something was last marked here.
    var date: Date { marks[marks.count - 1].date }
    var note: String? { marks.reduce(nil) { Mark.joined($0, $1.note) } }
    var sheets: [UUID] { marks.reduce(nil) { Mark.joined($0, $1.sheets) } ?? [] }
    var isNoted: Bool { marks.contains(where: \.isNoted) }
    var kind: String { marks.map(\.kind).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ") }

    init(_ marks: [Mark]) {
        self.marks = marks.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
        var span = self.marks[0]
        span.start = marks.map(\.start).min()!
        span.end = marks.map(\.end).max()!
        self.span = span
    }

    /// Those of one book, in its order.
    static func all(_ marks: [Mark]) -> [Entry] {
        marks.sorted { $0.start < $1.start }.reduce(into: [Entry]()) { all, mark in
            if let i = all.firstIndex(where: { $0.span.meets(mark) }) { all[i] = Entry(all[i].marks + [mark]) }
            else { all.append(Entry([mark])) }
        }
        .sorted { ($0.span.start, $0.span.date) < ($1.span.start, $1.span.date) }
    }

    /// Whether this mark, perhaps erased since, was of this passage.
    func holds(_ mark: Mark) -> Bool { marks.contains { $0.id == mark.id || $0.meets(mark) } }
}

nonisolated extension Int {
    /// Written as in Italian Bibles, from this verse to another of the same book.
    func reference(to end: Int) -> String {
        let from = "\(self / 1000),\(self % 1000)"
        if end == self { return from }
        return end / 1000 == self / 1000 ? "\(from)-\(end % 1000)" : "\(from) - \(end / 1000),\(end % 1000)"
    }
}

/// Every mark, kept on the device.
@Observable final class Marks {
    private(set) var all: [Mark] = []
    /// What the marks were before each change, latest last.
    private var past: [[Mark]] = []
    /// How many of the last changes took something out of the bookmark.
    private(set) var removals = 0
    @ObservationIgnored private let store: Store<[Mark]>

    var canUndo: Bool { !past.isEmpty }
    /// False while the saved marks may still have to be read.
    var isLoaded: Bool { store.canSave }
    var wasFound: Bool { store.wasFound }
    var isSaved: Bool { store.isSaved }

    init(file: URL = .applicationSupportDirectory.appending(path: "Marks.json")) {
        store = Store(file: file)
        if let saved = load() { all = saved }
    }

    /// Reads the file again if it could not be read when the app started.
    func retry() {
        guard !store.canSave else { return }
        if let saved = load() {
            all = saved
            forgetPast()
        } else { save() }
    }

    private func load() -> [Mark]? {
        // Older builds kept apart the two halves of a verse marked on two pages.
        store.load { $0.allSatisfy(\.isSound) }.map(Self.joined)
    }

    /// Always in the same order, so that every device joins the same marks into the same one.
    private static func joined(_ marks: [Mark]) -> [Mark] {
        marks.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }.reduce(into: []) { all, mark in
            let joins = mark.shape == .underline || mark.shape == .highlight
            all = joins ? Recognition.adding(mark, to: all, words: []) : all + [mark]
        }
    }

    /// Every mark, after another device has changed some.
    func receive(_ marks: [Mark]) {
        all = Self.joined(marks)
        // shortcut: the steps to take back are lost, change each of them too if two devices are ever used at once.
        forgetPast()
        save()
    }

    func change(to marks: [Mark]) {
        guard marks != all else { return }
        past.append(all)
        all = marks
        removals = 0
        save()
    }

    /// The same marks, better placed: not a step to take back.
    func mend(to marks: [Mark]) {
        guard isLoaded, marks != all else { return }
        all = marks
        save()
    }

    /// Takes them out of the bookmark, notes included.
    func remove(_ ids: Set<Mark.ID>) {
        guard all.contains(where: { ids.contains($0.id) }) else { return }
        let count = removals
        change(to: all.filter { !ids.contains($0.id) })
        removals = count + 1
    }

    /// Takes the drawing off the page. A note is not the eraser's to lose: it stays in the bookmark.
    func erase(_ ids: Set<Mark.ID>) {
        change(to: all.compactMap { mark in
            guard ids.contains(mark.id) else { return mark }
            return mark.isNoted ? mark.undrawn : nil
        })
    }

    func undo() {
        guard let last = past.popLast() else { return }
        all = last
        removals = max(0, removals - 1)
        save()
    }

    /// The page of a passage, or nil for an empty one, in place of these and of the notes it had when it was opened.
    /// What came from another device in the meantime stays. Not a step to take back, and no step taken back loses it.
    /// False if it could not be saved: then nothing has changed.
    @discardableResult func write(_ sheet: UUID?, for entry: Entry, replacing old: [UUID]) -> Bool {
        let ids = Set(entry.marks.map(\.id)), notes = Set(entry.marks.compactMap(\.note))
        func noted(_ marks: [Mark]) -> [Mark] {
            var marks = marks
            for i in marks.indices where ids.contains(marks[i].id) {
                let left = (marks[i].sheets ?? []).filter { !old.contains($0) }
                marks[i].sheets = left.isEmpty ? nil : left
                if let note = marks[i].note, notes.contains(note) { marks[i].note = nil }
            }
            guard let sheet else { return marks }
            if let i = marks.firstIndex(where: { ids.contains($0.id) }) {
                marks[i].sheets = [sheet] + (marks[i].sheets ?? [])
            } else {
                // Not drawn yet at that step, or taken out elsewhere while it was being written on.
                var mark = entry.span.undrawn
                (mark.note, mark.sheets) = (nil, [sheet])
                marks.append(mark)
            }
            return marks
        }
        let before = (all, past), new = noted(all)
        // A note put into a step only to keep its page goes when the page is emptied.
        past = past.map { noted($0).filter { !ids.contains($0.id) || $0.shape != .note || $0.isNoted } }
        guard new != all || !isSaved else { return true }
        all = new
        save()
        if !isSaved { (all, past) = before }
        return isSaved
    }

    /// The pen has been put down or the page turned: what is written stays.
    func forgetPast() {
        past = []
        removals = 0
    }

    private func save() { store.save(all) }
}
