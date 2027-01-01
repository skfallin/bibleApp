import Foundation

nonisolated enum Version: String, Codable, CaseIterable, Sendable {
    // The raw value is the folder in Resources/Bible.
    case riveduta = "riv", diodati = "dio", libera = "fbl", nta = "nta", aperta = "otb"
    /// Not in the app, see OwnBible.
    case nuova = "nr", riveduta2020 = "r20", cei = "cei"

    var isOwn: Bool { self == .nuova || self == .riveduta2020 || self == .cei }
    /// Those that come with the app.
    static let bundled = allCases.filter { !$0.isOwn }
    #if STORE
    // The cases stay, for the marks made on them that come from iCloud.
    var isAvailable: Bool { !isOwn }
    #else
    var isAvailable: Bool { !isOwn || FileManager.default.fileExists(atPath: OwnBible.folder(self).path) }
    #endif

    var name: String {
        switch self {
        case .riveduta: "Riveduta"
        case .diodati: "Diodati"
        case .libera: "Bibbia della libertà"
        case .nta: "Nuova Traduzione Aperta"
        case .aperta: "Bibbia Aperta"
        case .nuova: "Nuova Riveduta"
        case .riveduta2020: "Riveduta 2020"
        case .cei: "CEI 2008"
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
        case .riveduta2020: "Riv. 20"
        case .cei: "CEI"
        }
    }
    /// Nil when the name already says it.
    var year: String? {
        switch self {
        case .riveduta: "1927"
        case .diodati: "1885"
        case .libera: "2026"
        case .nta: "2026"
        case .aperta: "2026"
        case .nuova: "1994"
        case .riveduta2020, .cei: nil
        }
    }
    var note: String? {
        switch self {
        case .libera: "bozza"
        case .nta: "in revisione"
        default: nil
        }
    }
    var details: String { [year, note].compactMap(\.self).joined(separator: ", ") }
    /// To choose among them, with the credit that some licenses ask for.
    var about: String {
        switch self {
        case .riveduta: "Revisione della Diodati sui testi ebraici e greci, preparata da un comitato protestante guidato da Giovanni Luzzi. L’italiano è solenne, con parole antiche come «Iddio» e «Figliuolo». Dio è «l’Eterno»."
        case .diodati: "La Bibbia storica dei protestanti italiani, tradotta da Giovanni Diodati nel 1607 e qui in un’edizione dell’Ottocento. È la più lontana dall’italiano di oggi: «acciocchè», «perciocchè». Tra parentesi quadre ci sono le parole aggiunte dal traduttore."
        case .libera: "Traduzione in italiano di oggi, pubblicata da eBible.org. È l’unica qui con i libri che le Bibbie protestanti non hanno, come Tobia, Sapienza e Maccabei. È ancora una bozza e mancano alcuni versetti, per esempio Luca 17:36 e Atti 8:37."
        case .nta: "Italiano di oggi. Parte dalla Bibbia Aperta e la corregge un libro alla volta su ebraico e greco, anche con l’aiuto dell’intelligenza artificiale e sempre con una revisione umana. Nella revisione 26.11 i libri già rivisti sono 31 su 66.\n\nNTA — Nuova Traduzione Aperta, derivata dalla Open Translation Bible, edizione italiana. CC BY-SA 4.0."
        case .aperta: "Italiano di oggi, da un progetto libero che pubblica la Bibbia in più di venti lingue. È il testo da cui parte la Nuova Traduzione Aperta, e le due si somigliano molto.\n\nBibbia Aperta — Open Translation Bible, edizione italiana. CC BY-SA 4.0."
        case .nuova: "La Riveduta portata in un italiano moderno dalla Società Biblica di Ginevra, con un nuovo confronto con i testi originali. Dio è «il SIGNORE»."
        case .riveduta2020: "La Riveduta senza le parole antiche, pubblicata da ADI-Media, la casa editrice delle Assemblee di Dio in Italia. Per il resto cambia poco: Dio è ancora «l’Eterno»."
        case .cei: "La traduzione ufficiale dei vescovi italiani, quella che si legge a messa. È cattolica: ha anche Tobia, Giuditta, Sapienza e gli altri libri aggiunti, e nei Salmi conta il titolo come versetto."
        }
    }
    var parts: [Part] { self == .libera || self == .cei ? Part.allCases : [.old, .new] }
    /// In reading order.
    var books: [Book] { parts.flatMap(books(in:)) }
    /// The books of a part, with the chapters this Bible gives them.
    func books(in part: Part) -> [Book] {
        guard self == .cei else { return part.books }
        // The Catholic books end with the second of the Maccabees, and three books are divided another way.
        let own = ["JOE": 4, "MAL": 3, "DAN": 14]
        return part.books.filter { !["PRM", "PSX", "3MA", "4MA"].contains($0.code) }
            .map { Book($0.code, $0.name, own[$0.code] ?? $0.chapters) }
    }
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
