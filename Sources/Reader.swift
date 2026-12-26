import Foundation

/// What is being read and how it looks. Survives closing the app.
@Observable final class Reader {
    static let sizes: [Double] = [14, 16, 18, 20, 23, 26, 30]

    @ObservationIgnored private let defaults: UserDefaults
    var version: Version {
        didSet {
            defaults.set(version.rawValue, forKey: "version")
            if !version.books.contains(where: { $0.code == place.book }) { place = Self.canonical(place) }
        }
    }
    var size: Double { didSet { defaults.set(size, forKey: "size") } }
    var place: Place {
        didSet {
            defaults.set(place.book, forKey: "book")
            defaults.set(place.verse, forKey: "verse")
            defaults.set(place.offset, forKey: "offset")
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let version = defaults.string(forKey: "version").flatMap(Version.init) ?? .riveduta
        self.version = version
        size = Self.sizes.contains(defaults.double(forKey: "size")) ? defaults.double(forKey: "size") : 18
        let book = defaults.string(forKey: "book")
        place = version.books.contains { $0.code == book }
            ? Place(book: book!, verse: defaults.integer(forKey: "verse"), offset: max(0, defaults.integer(forKey: "offset")))
            : Place(book: "JOH", verse: 1001)
    }

    /// Where to land when the new version does not have the added book that was open.
    private static func canonical(_ place: Place) -> Place {
        place.book == "ESG" ? Place(book: "EST", verse: place.verse) : Place(book: "GEN", verse: 1001)
    }
}
