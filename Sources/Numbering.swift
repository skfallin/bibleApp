/// Bibles number a few verses differently. The Riveduta is the reference; the others list where they depart from it.
/// Found by comparing the texts word by word.
nonisolated enum Numbering {
    /// Verses first...last of the Riveduta start at `to` in the other Bible.
    typealias Run = (first: Int, last: Int, to: Int)

    private static let runs: [Version: [String: [Run]]] = [
        .cei: ceiRuns,
        .libera: ["ROM": [(16025, 16027, 14024)]],
        .diodati: [
            "GEN": [(35023, 35029, 35024)],
            "EXO": [(36001, 36001, 35036), (36002, 36038, 36001)],
            "NUM": [(8026, 8026, 8025), (12016, 12016, 13001), (13001, 13033, 13002)],
            "DEU": [(4049, 4049, 4048)],
            "1SA": [(23029, 23029, 24001), (24001, 24022, 24002), (30031, 30031, 30030)],
            "2SA": [(20026, 20026, 20025)],
            "1KI": [(22044, 22053, 22045)],
            "1CH": [(20008, 20008, 20007)],
            "JOB": [(38039, 38041, 39001), (39001, 39030, 39004), (40001, 40005, 39034), (40006, 40024, 40001)],
            "PSA": [(18002, 18050, 18001)],
            "ECC": [(11009, 11010, 12001), (12001, 12014, 12003)],
            "ISA": [(9001, 9001, 8023), (9002, 9021, 9001), (21017, 21017, 21016), (50011, 50011, 50010)],
            "JER": [(16021, 16021, 16020), (20018, 20018, 20017)],
            "EZE": [(16063, 16063, 16062), (20045, 20049, 21001), (21001, 21032, 21006)],
            "HOS": [(11012, 11012, 12001), (12001, 12014, 12002)],
            "JON": [(1017, 1017, 2001), (2001, 2010, 2002)],
            "ACT": [(19041, 19041, 19040)],
            "2CO": [(1024, 1024, 1023), (13014, 13014, 13013)],
            "GAL": [(3029, 3029, 3030)],
            "COL": [(4001, 4001, 3026), (4002, 4018, 4001)],
            "REV": [(7017, 7017, 7016)],
        ],
        .nta: [
            "LEV": [(6001, 6007, 5020), (6008, 6030, 6001)],
            "DEU": [(29001, 29001, 28069), (29002, 29029, 29001)],
            "1SA": [(23029, 23029, 24001), (24001, 24022, 24002)],
            "1KI": [(22044, 22053, 22045)],
            "1CH": [(12005, 12040, 12006)],
            "2CH": [(14001, 14001, 13023), (14002, 14015, 14001)],
            "JOB": [(41001, 41008, 40025), (41009, 41034, 41001)],
            "ECC": [(11009, 11010, 12001), (12001, 12014, 12003)],
            "SOL": [(6013, 6013, 7001), (7001, 7013, 7002)],
            "ISA": [(9001, 9001, 8023), (9002, 9021, 9001)],
            "EZE": [(20045, 20049, 21001), (21001, 21032, 21006)],
            "HOS": [(11012, 11012, 12001), (12001, 12014, 12002)],
            "JON": [(1017, 1017, 2001), (2001, 2010, 2002)],
            "MIC": [(5001, 5001, 4014), (5002, 5015, 5001)],
        ],
    ]

    /// Verses of a Bible that belong to the verse before them in the Riveduta.
    private static let split: [Version: [String: [Int: Int]]] = [
        .cei: ceiSplit,
        .diodati: [
            "1SA": [20043: 20042], "JDG": [5032: 5031], "MAR": [9051: 9050], "3JO": [1015: 1014], "REV": [12018: 13001],
        ],
        .nta: [
            "1SA": [20043: 20042], "1KI": [22044: 22043], "1CH": [12005: 12004],
            "REV": [12018: 12017], "3JO": [1015: 1014], "2CO": [13013: 13014],
        ],
        .aperta: ["3JO": [1015: 1014]],
        .nuova: ["MAR": [9051: 9050]],
        .riveduta2020: ["MAR": [9051: 9050], "PSA": [123005: 123004]],
    ]

    /// Verses of the Riveduta that land on the verse of the other Bible, where the runs cannot say it.
    private static let back: [Version: [String: [Int: Int]]] = [
        .cei: ceiBack,
        .nta: [
            "2SA": [20026: 20025], "PSA": [13006: 13005], "2CO": [13013: 13013, 13014: 13013],
        ],
    ]

    /// The Nuova Riveduta and the Riveduta 2020 count like the NTA, but for the verses in `split`.
    private static func like(_ version: Version) -> Version { version == .nuova || version == .riveduta2020 ? .nta : version }

    /// Nil when the other Bible lacks the book, or the chapter.
    static func verse(_ verse: Int, book: String, from: Version, to: Version) -> Int? {
        guard let target = to.books.first(where: { $0.code == book }) else { return nil }
        guard from != to else { return verse }
        let there = away(home(verse, from, book), to, book)
        return there / 1000 > target.chapters ? nil : there
    }

    private static func away(_ verse: Int, _ version: Version, _ book: String) -> Int {
        if let there = back[like(version)]?[book]?[verse] { return there }
        let moves = runs[like(version)]?[book] ?? []
        return moves.first { $0.first...$0.last ~= verse }.map { $0.to + verse - $0.first } ?? verse
    }

    private static func home(_ verse: Int, _ version: Version, _ book: String) -> Int {
        if let whole = (split[version]?[book] ?? split[like(version)]?[book])?[verse] { return whole }
        let moves = runs[like(version)]?[book] ?? []
        if let run = moves.first(where: { $0.to...($0.to + $0.last - $0.first) ~= verse }) { return run.first + verse - run.to }
        // The number belongs to a verse that moved: this one is the second half of the verse before.
        return moves.contains { $0.first...$0.last ~= verse } ? home(verse - 1, version, book) : verse
    }
}
