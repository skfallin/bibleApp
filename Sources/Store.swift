import Foundation

/// A JSON file kept on the device. What cannot be read is never written over.
final class Store<Value: Codable> {
    private let file: URL
    /// False while the file may hold something not read yet: iOS can start the app before the phone is unlocked.
    private(set) var canSave = false
    /// Whether the file was there and could be read.
    private(set) var wasFound = false
    /// Whether the file holds the last value given to it.
    private(set) var isSaved = true

    init(file: URL) { self.file = file }

    /// Nil when there is nothing to read, or nothing that can be. `isSound` turns down values the app cannot work with.
    func load(where isSound: (Value) -> Bool = { _ in true }) -> Value? {
        canSave = false
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch {
            canSave = (error as? CocoaError)?.code == .fileReadNoSuchFile
            if !canSave { NSLog("%@ not read: %@", file.lastPathComponent, "\(error)") }
            return nil
        }
        if let value = try? JSONDecoder().decode(Value.self, from: data), isSound(value) {
            canSave = true
            wasFound = true
            isSaved = true
            return value
        }
        // Set aside for a build that can read it.
        let name = "\(file.deletingPathExtension().lastPathComponent)-\(UUID().uuidString).json"
        do {
            try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appending(path: name))
            canSave = true
        } catch {
            NSLog("%@ not set aside: %@", file.lastPathComponent, "\(error)")
        }
        return nil
    }

    func save(_ value: Value) {
        isSaved = false
        guard canSave else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: file, options: .atomic)
            isSaved = true
        } catch {
            // shortcut: a full disk is only logged, tell the reader if it ever happens to someone.
            NSLog("%@ not saved: %@", file.lastPathComponent, "\(error)")
        }
    }
}
