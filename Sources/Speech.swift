import Foundation

/// The words Jesus speaks, found in any version. The table says which part of a verse is his in an English Bible that
/// marks it (tools/gesu.py); here that part is moved onto the quotation marks of the Italian text or, without them, onto its punctuation.
nonisolated enum Speech {
    /// Verse of the Riveduta to the pieces he speaks, in thousandths of the verse.
    private static let table: [String: [String: [[Int]]]] = {
        // Bundled with the app, like the texts.
        let url = Bundle.main.url(forResource: "jesus", withExtension: "json", subdirectory: "Study")!
        return try! JSONDecoder().decode([String: [String: [[Int]]]].self, from: Data(contentsOf: url))
    }()

    /// The few verses the rules get wrong, by hand: the first and last words he speaks, or none.
    static let corrections: [Version: [String: [Int: [String]]]] = {
        let modern: [String: [Int: [String]]] = [
            "MAT": [15034: ["“Quanti", "avete?”"]],
            "MAR": [6031: ["“Venite", "un po'.”"], 8029: ["“Ma voi", "io sia?”"], 12037: ["", "figlio?”"]],
            "LUK": [9020: ["“Ma voi", "io sia?”"], 9055: [], 9056: [], 16015: ["“Voi", ""], 20023: []],
            "JOH": [6067: ["“Volete", "voi?”"], 8033: [], 9011: []],
            "ACT": [1004: []], "REV": [1011: []],
        ]
        return [
            .riveduta: [
                "MAT": [16014: ["E voi, chi", ""], 16015: []],
                "MAR": [8021: ["Non capite", ""], 10038: ["", "io son battezzato?"]],
                "LUK": [8045: ["Chi m’ha", "toccato?"], 9055: [], 9056: [], 22035: ["Quando", "mai niente?"]],
                "JOH": [8011: ["Neppure", ""]], "ACT": [9005: ["Io son Gesù", ""]],
            ],
            .diodati: [
                "MAT": [9024: ["", "ma dorme."]], "MAR": [10038: ["Voi non", "battezzato?"]],
                "LUK": [19042: ["", ""], 22042: ["Padre", ""]], "JOH": [8041: []], "REV": [1008: ["", "la fine,"]],
            ],
            .nta: modern, .aperta: modern,
        ]
    }()

    /// Verse to ranges of its text as the page shows it.
    static func ranges(_ book: String, _ version: Version, in verses: [[String]]) -> [Int: [Range<Int>]] {
        guard let said = table[book] else { return [:] }
        let shown = verses.map { $0.map { BookText.words($0, marksAddedWords: version == .diodati).map(\.text).joined() } }
        var out = ranges(in: shown, marked: version != .riveduta && version != .diodati) { verse in
            Numbering.verse(verse, book: book, from: version, to: .riveduta).flatMap { said[String($0)] }
        }
        for (verse, words) in corrections[version]?[book] ?? [:] {
            out[verse] = words.isEmpty ? [] : stretch(from: words[0], to: words[1], in: shown[verse / 1000 - 1][verse % 1000 - 1]).map { [$0] }
        }
        return out
    }

    /// `marked`: the text puts speech in quotation marks.
    static func ranges(in verses: [[String]], marked: Bool, said: (Int) -> [[Int]]?) -> [Int: [Range<Int>]] {
        var out: [Int: [Range<Int>]] = [:]
        // A speech in quotation marks can go on for many verses.
        var open: Set<unichar> = []
        for (c, chapter) in verses.enumerated() {
            for (v, verse) in chapter.enumerated() {
                let text = Array(verse.utf16), quotes = quoted(text, &open), id = (c + 1) * 1000 + v + 1
                guard !text.isEmpty, let pieces = said(id) else { continue }
                let found = pieces.flatMap { piece in
                    // The Riveduta has marks only for what he quotes.
                    if !marked, piece == [0, 1000] { return [0..<text.count] }
                    let from = piece[0] * text.count / 1000, to = piece[1] * text.count / 1000
                    return matching(from..<max(from + 1, to), quotes, of: text.count) ?? [between(piece, text)]
                }
                out[id] = found.filter { !$0.isEmpty }
            }
        }
        return out
    }

    private static func stretch(from: String, to: String, in text: String) -> Range<Int>? {
        let text = text as NSString
        let start = from.isEmpty ? 0 : text.range(of: from).location
        let end = to.isEmpty ? text.length : NSMaxRange(text.range(of: to))
        return start < end && end <= text.length ? start..<end : nil
    }

    private static let closing: [unichar: unichar] = [0xBB: 0xAB, 0x201D: 0x201C]

    /// What stands inside « », “ ” or " ", marks included.
    private static func quoted(_ text: [unichar], _ open: inout Set<unichar>) -> [Range<Int>] {
        var starts = Dictionary(uniqueKeysWithValues: open.map { ($0, 0) }), out: [Range<Int>] = []
        for (i, mark) in text.enumerated() {
            // The straight mark opens after a space and closes after a word.
            let opens = mark == 0x22 && (i == 0 || [0x20, 0x28, 0xAB, 0x201C].contains(text[i - 1]))
            if mark == 0xAB || mark == 0x201C || opens {
                if starts[mark] == nil { starts[mark] = i }
            } else if let start = starts.removeValue(forKey: closing[mark] ?? mark), mark == 0x22 || closing[mark] != nil {
                out.append(start..<i + 1)
            }
        }
        open = Set(starts.keys)
        return out + starts.values.map { $0..<text.count } + single(text)
    }

    /// What stands inside ‘ ’. The closing mark is also the apostrophe, so the last one before the next quotation is taken.
    private static func single(_ text: [unichar]) -> [Range<Int>] {
        text.indices.filter { text[$0] == 0x2018 }.map { start in
            let next = text[(start + 1)...].firstIndex { [0x2018, 0x201D, 0x22].contains($0) } ?? text.count
            let end = (start..<next).last { text[$0] == 0x2019 && ($0 + 1 == text.count || !CharacterSet.letters.contains(UnicodeScalar(text[$0 + 1]) ?? " ")) }
            return start..<(end.map { $0 + 1 } ?? next)
        }
    }

    /// The quotations that take the place of a piece, or nil when none does.
    private static func matching(_ piece: Range<Int>, _ quotes: [Range<Int>], of length: Int) -> [Range<Int>]? {
        func shared(_ quote: Range<Int>) -> Double { Double(quote.clamped(to: piece).count) }
        func likeness(_ quote: Range<Int>) -> Double { shared(quote) / Double(quote.count + piece.count - Int(shared(quote))) }
        guard let best = quotes.max(by: { likeness($0) < likeness($1) }), likeness(best) > 0.4 else {
            // A word or two, a little further on: «Vieni».
            func distance(_ quote: Range<Int>) -> Int { abs(quote.lowerBound - piece.lowerBound) + abs(quote.upperBound - piece.upperBound) }
            return quotes.min { distance($0) < distance($1) }.flatMap { distance($0) < length / 3 ? [$0] : nil }
        }
        // He may be interrupted: «…», disse, «…».
        return [best] + quotes.filter { !$0.overlaps(best) && shared($0) > 0.6 * Double($0.count) }
    }

    /// Without quotation marks a speech begins after a colon, or else after the nearest pause, and ends at a pause.
    private static func between(_ piece: [Int], _ text: [unichar]) -> Range<Int> {
        func pause(near place: Int, begins: Bool) -> Int {
            // The verse may not have the words that come before or after in the English one.
            var best = (at: begins ? 0 : text.count, cost: 0.15 + abs(Double(begins ? 0 : 1000) - Double(place)) / 1000), clause = 0
            for i in text.indices where i + 1 == text.count || text[i + 1] == 0x20 {
                let at = min(i + 2, text.count), bracket = at < text.count && text[at] == 0x28
                guard var cost = bracket && !begins ? 0.1 : [0x3A: 0.5, 0x2E: 0.15, 0x3F: 0.15, 0x21: 0.15, 0x3B: 0.25, 0x2C: 0.4, 0x29: 0.15][text[i]] else { continue }
                if begins, text[i] == 0x3A {
                    let before = String(decoding: text[clause..<i], as: UTF16.self)
                    let speaks = before.contains(/\b(diss|dic|dir|cioè|detto|rispos|rispond|domand|grid|esclam|loro$|lui$|lei$)/.ignoresCase()) && !before.contains(/\b[Ee]ssi\b/)
                    cost = before.hasSuffix("Gesù") || speaks && before.contains("Gesù") ? 0 : speaks ? 0.03 : 0.25
                }
                if begins, i > 0, text[i - 1] == 0x29 { cost = 0.1 }
                if [0x3A, 0x2E, 0x3F, 0x21].contains(text[i]) { clause = at }
                let total = cost + abs(Double(at) / Double(text.count) - Double(place) / 1000)
                if total < best.cost { best = (at, total) }
            }
            return best.at
        }
        let from = piece[0] == 0 ? 0 : pause(near: piece[0], begins: true)
        let to = piece[1] == 1000 ? text.count : pause(near: piece[1], begins: false)
        return from..<max(from, to)
    }
}
