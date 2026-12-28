import Foundation

/// A Bible the reader owns and brings in from a file made by tools/nuova_riveduta.py. Its text is under copyright:
/// it stays on this device, out of iCloud and of the copies of the app.
nonisolated enum OwnBible {
    static let folder = URL.applicationSupportDirectory.appending(path: "Bible/\(Version.nuova.rawValue)")

    private struct File: Decodable {
        var version: String
        var books: [String: [[String]]]

        var isWhole: Bool {
            version == Version.nuova.rawValue && Version.nuova.books.allSatisfy { book in
                guard let chapters = books[book.code], chapters.count == book.chapters else { return false }
                // A place is chapter * 1000 + verse.
                return chapters.allSatisfy { 1..<1000 ~= $0.count && !$0.contains { $0.allSatisfy(\.isWhitespace) } }
            }
        }
    }

    /// All of it or nothing: what was there stays until the new one is complete.
    static func bring(_ file: URL, to folder: URL = folder) throws {
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
        let bible = try JSONDecoder().decode(File.self, from: Data(contentsOf: file))
        guard bible.isWhole else { throw CocoaError(.fileReadCorruptFile) }

        let files = FileManager.default
        var draft = folder.deletingLastPathComponent().appending(path: UUID().uuidString)
        try files.createDirectory(at: draft, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: draft) }
        for book in Version.nuova.books {
            try JSONEncoder().encode(bible.books[book.code]).write(to: draft.appending(path: "\(book.code).json"))
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try draft.setResourceValues(values)
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.moveItem(at: draft, to: folder)
    }

    /// Without the file, chapters with nothing in them.
    static func verses(_ book: Book, in folder: URL = folder) -> [[String]] {
        (try? JSONDecoder().decode([[String]].self, from: Data(contentsOf: folder.appending(path: "\(book.code).json"))))
            ?? Array(repeating: [], count: book.chapters)
    }
}
