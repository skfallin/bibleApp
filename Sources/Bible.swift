import Foundation

nonisolated enum Version: String, Codable, CaseIterable, Sendable {
    // The raw value is the folder in Resources/Bible.
    case riveduta = "riv", diodati = "dio", libera = "fbl", nta = "nta", aperta = "otb"
    /// Not in the app, see OwnBible.
    case nuova = "nr"

    /// Those that come with the app.
    static let bundled = allCases.filter { $0 != .nuova }
    var isAvailable: Bool { self != .nuova || FileManager.default.fileExists(atPath: OwnBible.folder.path) }

    var name: String {
        switch self {
        case .riveduta: "Riveduta"
        case .diodati: "Diodati"
        case .libera: "Bibbia della libertà"
        case .nta: "Nuova Traduzione Aperta"
        case .aperta: "Bibbia Aperta"
        case .nuova: "Nuova Riveduta"
        }
    }
    /// For the margin of the page.
    var short: String {
        switch self {
        case .riveduta: "Riv."
        case .diodati: "Diod."
        case .libera: "Lib."
        case .nta: "NTA"
        case .aperta: "Ap."
        case .nuova: "N. Riv."
        }
    }
    var year: String {
        switch self {
        case .riveduta: "1927"
        case .diodati: "1885"
        case .libera: "2026"
        case .nta: "2026"
        case .aperta: "2026"
        case .nuova: "1994"
        }
    }
    var note: String? {
        switch self {
        case .libera: "bozza"
        case .nta: "in revisione"
        default: nil
        }
    }
    var parts: [Part] { self == .libera ? Part.allCases : [.old, .new] }
    /// In reading order.
    var books: [Book] { parts.flatMap(\.books) }
}

nonisolated enum Part: CaseIterable, Sendable {
    case old, new, added

    var name: String {
        switch self {
        case .old: "Antico Testamento"
        case .new: "Nuovo Testamento"
        case .added: "Libri aggiunti"
        }
    }
    var short: String {
        switch self {
        case .old: "Antico"
        case .new: "Nuovo"
        case .added: "Aggiunti"
        }
    }
    var books: [Book] {
        switch self {
        case .old: Book.old
        case .new: Book.new
        case .added: Book.added
        }
    }
}

/// Where the reader is, in terms that survive a new text size, page shape or version.
nonisolated struct Place: Equatable, Sendable {
    var book: String
    /// Chapter * 1000 + verse.
    var verse: Int
    /// Characters into the verse.
    var offset = 0
}

nonisolated struct Book: Hashable, Sendable {
    let code: String
    let name: String
    let chapters: Int

    init(_ code: String, _ name: String, _ chapters: Int) {
        self.code = code
        self.name = name
        self.chapters = chapters
    }

    /// As it reads before a chapter number.
    var singular: String { code == "PSA" ? "Salmo" : name }

    static let old = [
        Book("GEN", "Genesi", 50), Book("EXO", "Esodo", 40), Book("LEV", "Levitico", 27),
        Book("NUM", "Numeri", 36), Book("DEU", "Deuteronomio", 34), Book("JOS", "Giosuè", 24),
        Book("JDG", "Giudici", 21), Book("RUT", "Rut", 4), Book("1SA", "1 Samuele", 31),
        Book("2SA", "2 Samuele", 24), Book("1KI", "1 Re", 22), Book("2KI", "2 Re", 25),
        Book("1CH", "1 Cronache", 29), Book("2CH", "2 Cronache", 36), Book("EZR", "Esdra", 10),
        Book("NEH", "Neemia", 13), Book("EST", "Ester", 10), Book("JOB", "Giobbe", 42),
        Book("PSA", "Salmi", 150), Book("PRO", "Proverbi", 31), Book("ECC", "Ecclesiaste", 12),
        Book("SOL", "Cantico dei cantici", 8), Book("ISA", "Isaia", 66), Book("JER", "Geremia", 52),
        Book("LAM", "Lamentazioni", 5), Book("EZE", "Ezechiele", 48), Book("DAN", "Daniele", 12),
        Book("HOS", "Osea", 14), Book("JOE", "Gioele", 3), Book("AMO", "Amos", 9), Book("OBA", "Abdia", 1),
        Book("JON", "Giona", 4), Book("MIC", "Michea", 7), Book("NAH", "Naum", 3), Book("HAB", "Abacuc", 3),
        Book("ZEP", "Sofonia", 3), Book("HAG", "Aggeo", 2), Book("ZEC", "Zaccaria", 14),
        Book("MAL", "Malachia", 4),
    ]
    static let new = [
        Book("MAT", "Matteo", 28), Book("MAR", "Marco", 16), Book("LUK", "Luca", 24),
        Book("JOH", "Giovanni", 21), Book("ACT", "Atti", 28), Book("ROM", "Romani", 16),
        Book("1CO", "1 Corinzi", 16), Book("2CO", "2 Corinzi", 13), Book("GAL", "Galati", 6),
        Book("EPH", "Efesini", 6), Book("PHI", "Filippesi", 4), Book("COL", "Colossesi", 4),
        Book("1TH", "1 Tessalonicesi", 5), Book("2TH", "2 Tessalonicesi", 3), Book("1TI", "1 Timoteo", 6),
        Book("2TI", "2 Timoteo", 4), Book("TIT", "Tito", 3), Book("PHM", "Filemone", 1),
        Book("HEB", "Ebrei", 13), Book("JAM", "Giacomo", 5), Book("1PE", "1 Pietro", 5),
        Book("2PE", "2 Pietro", 3), Book("1JO", "1 Giovanni", 5), Book("2JO", "2 Giovanni", 1),
        Book("3JO", "3 Giovanni", 1), Book("JUD", "Giuda", 1), Book("REV", "Apocalisse", 22),
    ]
    static let added = [
        Book("TOB", "Tobia", 14), Book("JDT", "Giuditta", 16), Book("ESG", "Ester greco", 10),
        Book("WIS", "Sapienza", 19), Book("SIR", "Siracide", 51), Book("BAR", "Baruc", 6),
        Book("1MA", "1 Maccabei", 16), Book("2MA", "2 Maccabei", 15), Book("PRM", "Preghiera di Manasse", 1),
        Book("PSX", "Salmo 151", 1), Book("3MA", "3 Maccabei", 7), Book("4MA", "4 Maccabei", 18),
    ]
}
