import Foundation
import Observation

/// Who reads, and the appointments they have with the book.
nonisolated struct Person: Codable, Equatable {
    var name = ""
    var avatar = "tabby-cat"
    var reminders = false
    var habit = Habit(goal: Pace.sometimes.goal, from: Day.of(.now))
    /// The first run is over.
    var isReady = false
}

/// The profile, kept on the device.
@Observable final class Profile {
    var person = Person() {
        didSet { if person != oldValue { save() } }
    }
    @ObservationIgnored private let file: URL

    init(file: URL = .applicationSupportDirectory.appending(path: "Profile.json")) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else { return }
        do {
            person = try JSONDecoder().decode(Person.self, from: data)
        } catch {
            // Never write over a profile this build cannot read.
            let name = "Profile-\(Int(Date().timeIntervalSince1970)).json"
            try? FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appending(path: name))
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(person).write(to: file, options: .atomic)
        } catch {
            // shortcut: a full disk is only logged, tell the reader if it ever happens to someone.
            NSLog("Profile not saved: \(error)")
        }
    }
}

nonisolated extension Goal {
    var rhythm: String {
        switch every {
        case 1: "ogni giorno"
        case 7: "ogni settimana"
        default: "ogni \(every) giorni"
        }
    }
    var amount: String {
        switch chapters {
        case nil: "\(minutes) minuti"
        case 1: "1 capitolo"
        case let count?: "\(count) capitoli"
        }
    }
    var time: String { String(format: "%02d:%02d", hour, minute) }
    var atTime: String { hour == 1 ? "all’\(time)" : "alle \(time)" }
}

nonisolated extension Day {
    /// "oggi", "domani" or "martedì 29".
    static func name(_ day: Int, from today: Int) -> String {
        switch day - today {
        case ...0: return "oggi"
        case 1: return "domani"
        default:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "it_IT")
            formatter.timeZone = .gmt
            formatter.dateFormat = "EEEE d"
            return formatter.string(from: Date(timeIntervalSince1970: Double(day) * 86400))
        }
    }
}
