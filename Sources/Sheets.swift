import Foundation

/// The pages of notes, a file each. A file is never written over: a page changed is another one, with a name of its own,
/// so that a mark, a step taken back and iCloud each say with a name alone which page they mean.
nonisolated enum Sheets {
    static let folder = URL.applicationSupportDirectory.appending(path: "Sheets")

    static func file(_ id: UUID) -> URL { folder.appending(path: id.uuidString) }
    static func isHere(_ id: UUID) -> Bool { FileManager.default.fileExists(atPath: file(id).path) }

    static func keep(_ data: Data) throws -> UUID {
        let id = UUID()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: file(id), options: .atomic)
        return id
    }

    /// A page that came from iCloud, whose own copy does not last.
    static func keep(_ copy: URL, as id: UUID) {
        guard !isHere(id) else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(contentsOf: copy).write(to: file(id), options: .atomic)
        } catch { NSLog("Page of notes not kept: %@", "\(error)") }
    }

    /// Throws away the pages no mark has any more. Only as the app opens: later a step taken back may want them.
    static func sweep(keeping marks: [Mark], in folder: URL = folder) {
        let kept = Set(marks.flatMap { $0.sheets ?? [] }.map(\.uuidString))
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where !kept.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }
}
