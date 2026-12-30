import Foundation

/// A Bible the reader owns and brings in from a file made by tools/own_bible.py. Its text is under copyright:
/// it stays on this device, out of iCloud and of the copies of the app.
nonisolated enum OwnBible {
    static let root = URL.applicationSupportDirectory.appending(path: "Bible")
    static func folder(_ version: Version, in root: URL = root) -> URL { root.appending(path: version.rawValue) }

    private struct File: Decodable {
        var version: Version
        var books: [String: [[String]]]

        var isWhole: Bool {
            version.isOwn && version.books.allSatisfy { book in
                guard let chapters = books[book.code], chapters.count == book.chapters else { return false }
                // A place is chapter * 1000 + verse.
                return chapters.allSatisfy { chapter in
                    // The CEI skips a few numbers: there a verse can be empty, a chapter cannot.
                    let blank = chapter.count { $0.allSatisfy(\.isWhitespace) }
                    return 1..<1000 ~= chapter.count && (version == .cei ? blank < chapter.count : blank == 0)
                }
            }
        }
    }

    /// All of it or nothing: what was there stays until the new one is complete.
    static func bring(_ file: URL, to root: URL = root) throws -> Version {
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
        let bible = try JSONDecoder().decode(File.self, from: Data(contentsOf: file))
        guard bible.isWhole else { throw CocoaError(.fileReadCorruptFile) }

        let files = FileManager.default, folder = folder(bible.version, in: root)
        var draft = root.appending(path: UUID().uuidString)
        try files.createDirectory(at: draft, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: draft) }
        // Before there is anything in it.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try draft.setResourceValues(values)
        for book in bible.version.books {
            try JSONEncoder().encode(bible.books[book.code]).write(to: draft.appending(path: "\(book.code).json"))
        }
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.moveItem(at: draft, to: folder)
        return bible.version
    }

    /// Without the file, chapters with nothing in them.
    static func verses(_ book: Book, _ version: Version, in root: URL = root) -> [[String]] {
        (try? JSONDecoder().decode([[String]].self, from: Data(contentsOf: folder(version, in: root).appending(path: "\(book.code).json"))))
            ?? Array(repeating: [], count: book.chapters)
    }
}
