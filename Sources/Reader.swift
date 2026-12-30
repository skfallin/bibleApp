import Foundation

/// What is being read and how it looks. Survives closing the app.
@Observable final class Reader {
    static let sizes: [Double] = [14, 16, 18, 20, 23, 26, 30]
    static let zooms: [Double] = [1, 1.25, 1.5, 1.75, 2, 2.5]

    @ObservationIgnored private let defaults: UserDefaults
    var version: Version {
        didSet {
            defaults.set(version.rawValue, forKey: "version")
            if !version.books.contains(where: { $0.code == place.book }) { place = Self.canonical(place) }
        }
    }
    /// Left out of the Aa menu. A mark or a bookmark can still open them.
    var hidden: Set<Version> { didSet { defaults.set(hidden.map(\.rawValue), forKey: "hidden") } }
    /// To choose from. The open one is always among them.
    var versions: [Version] { Version.allCases.filter { $0 == version || $0.isAvailable && !hidden.contains($0) } }
    var size: Double { didSet { defaults.set(size, forKey: "size") } }
    var place: Place {
        didSet {
            defaults.set(place.book, forKey: "book")
            defaults.set(place.verse, forKey: "verse")
            defaults.set(place.offset, forKey: "offset")
        }
    }

    var typeface: Typeface { didSet { defaults.set(typeface.rawValue, forKey: "typeface") } }
    var leading: Leading { didSet { defaults.set(leading.rawValue, forKey: "leading") } }
    var jesus: JesusColor { didSet { defaults.set(jesus.rawValue, forKey: "jesus") } }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    /// The papers for the light and for the dark.
    private var day: Paper { didSet { defaults.set(day.rawValue, forKey: "day") } }
    private var night: Paper { didSet { defaults.set(night.rawValue, forKey: "night") } }
    /// Of the device; counts when the appearance follows it.
    var systemIsDark = false
    var paper: Paper {
        get { (appearance == .system ? systemIsDark : appearance == .dark) ? night : day }
        set { if newValue.isDark { night = newValue } else { day = newValue } }
    }
    var look: Look { Look(typeface: typeface, leading: leading, paper: paper, jesus: jesus) }
    /// How close every page is held when it opens.
    var zoom: Double { didSet { defaults.set(zoom, forKey: "zoom") } }

    /// The verse where the reading stopped, put there by hand.
    var stop: Stop? { didSet { defaults.set(stop.flatMap { try? JSONEncoder().encode($0) }, forKey: "stop") } }

    /// First and last verse beginning on the open pages. The book says it as pages turn.
    var visible: ClosedRange<Int>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let last = defaults.string(forKey: "version").flatMap(Version.init) ?? .riveduta
        // The reader's own Bible does not come back with a backup of the iPhone.
        let version = last.isAvailable ? last : .riveduta
        self.version = version
        hidden = Set((defaults.stringArray(forKey: "hidden") ?? []).compactMap(Version.init))
        size = Self.sizes.contains(defaults.double(forKey: "size")) ? defaults.double(forKey: "size") : 18
        func saved<T: RawRepresentable<String>>(_ key: String, _ other: T) -> T { defaults.string(forKey: key).flatMap(T.init) ?? other }
        typeface = saved("typeface", .iowan)
        leading = saved("leading", .normal)
        jesus = saved("jesus", .normal)
        appearance = saved("appearance", .light)
        let day = saved("day", Paper.ivory), night = saved("night", Paper.night)
        self.day = day.isDark ? .ivory : day
        self.night = night.isDark ? night : .night
        zoom = Self.zooms.contains(defaults.double(forKey: "zoom")) ? defaults.double(forKey: "zoom") : 1
        stop = defaults.data(forKey: "stop").flatMap { try? JSONDecoder().decode(Stop.self, from: $0) }
        let book = defaults.string(forKey: "book")
        place = version.books.contains { $0.code == book }
            ? Place(book: book!, verse: defaults.integer(forKey: "verse"), offset: max(0, defaults.integer(forKey: "offset")))
            : Place(book: "JOH", verse: 1001)
    }

    /// Goes back to a mark, in the open version when it has the passage.
    func open(_ mark: Mark) {
        if mark.version != version {
            if let here = Numbering.verse(mark.start.verse, book: mark.book, from: mark.version, to: version) {
                place = Place(book: mark.book, verse: here)
                return
            }
            version = mark.version
        }
        guard let book = version.books.first(where: { $0.code == mark.book }) else { return }
        let offset = BookText.offset(of: mark.start, in: BookText.verses(book, version), version)
        place = Place(book: mark.book, verse: mark.start.verse, offset: offset)
    }

    /// Stays in the version being read, unless that one lacks the book.
    func open(_ stop: Stop) {
        let verse = stop.verse(in: version)
        if verse == nil { version = stop.version }
        place = Place(book: stop.book, verse: verse ?? stop.verse, offset: 0)
    }

    /// Where to land when the new version does not have the added book that was open.
    private static func canonical(_ place: Place) -> Place {
        place.book == "ESG" ? Place(book: "EST", verse: place.verse) : Place(book: "GEN", verse: 1001)
    }
}

/// A verse to come back to, with the number it has in the version it was chosen in.
nonisolated struct Stop: Codable, Equatable {
    var version: Version
    var book: String
    var verse: Int

    /// Nil when that version lacks the book.
    func verse(in other: Version) -> Int? { Numbering.verse(verse, book: book, from: version, to: other) }
}
