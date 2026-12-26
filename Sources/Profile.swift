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
        didSet { if person != oldValue { store.save(person) } }
    }
    @ObservationIgnored private let store: Store<Person>
    /// False while the saved profile may still have to be read.
    var isLoaded: Bool { store.canSave }
    var wasFound: Bool { store.wasFound }
    var isSaved: Bool { store.isSaved }

    init(file: URL = .applicationSupportDirectory.appending(path: "Profile.json")) {
        store = Store(file: file)
        if let saved = store.load() { person = saved }
    }

    /// Reads the file again if it could not be read when the app started.
    func retry() {
        guard !store.canSave else { return }
        if let saved = store.load() { person = saved } else { store.save(person) }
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
