import Foundation

nonisolated struct Goal: Codable, Equatable {
    /// Days from one appointment to the next.
    var every = 1
    var minutes = 10
    /// When set, the goal is this many chapters and the minutes wait for it to go back to nil.
    var chapters: Int?
    var hour = 21
    var minute = 0
}

/// How often someone reads, as they say it on the first run, and the goal that suits it.
nonisolated enum Pace: String, CaseIterable, Codable {
    case starting, sometimes, often

    var goal: Goal {
        switch self {
        case .starting: Goal(every: 3, minutes: 5)
        case .sometimes: Goal(every: 2, minutes: 10)
        case .often: Goal(every: 1, minutes: 20)
        }
    }
}

/// A date on the calendar as a plain number: once written, no time zone or clock change can move it.
nonisolated enum Day {
    private static let utc = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    static func of(_ date: Date, in zone: TimeZone = .current) -> Int {
        var local = utc
        local.timeZone = zone
        let start = utc.date(from: local.dateComponents([.year, .month, .day], from: date))!
        return Int((start.timeIntervalSince1970 / 86400).rounded(.down))
    }

    /// Year, month and day, with no time zone: they mean that date wherever the phone is.
    static func components(_ day: Int) -> DateComponents {
        utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(day) * 86400))
    }
}

/// The appointments someone has with the book. An appointment covers the days after the one before it,
/// up to its own, and is kept when one of those days reaches the minutes or the chapters of the goal.
/// Nothing is counted in advance: the streak always follows from what was read and what the goal was.
nonisolated struct Habit: Codable, Equatable {
    struct Change: Codable, Equatable {
        var day: Int
        var goal: Goal

        var isSound: Bool {
            (0...1_000_000).contains(day) && (1...365).contains(goal.every) && (1...1440).contains(goal.minutes)
                && (1...1500).contains(goal.chapters ?? 1) && (0...23).contains(goal.hour) && (0...59).contains(goal.minute)
        }
    }

    private(set) var changes: [Change]
    private(set) var seconds: [Int: Double] = [:]
    /// The chapters finished each day, like "JOH.3".
    private(set) var chapters: [Int: Set<String>] = [:]
    /// The verses seen of the chapters not finished yet: one can take several days.
    private var begun: [String: Set<Int>] = [:]

    init(goal: Goal, from day: Int) { changes = [Change(day: day, goal: goal)] }

    var goal: Goal { changes.last!.goal }

    mutating func add(_ time: Double, on day: Int) { seconds[day, default: 0] += time }

    /// The verses in sight, as chapter * 1000 + verse. A chapter is finished once all of its verses have been.
    mutating func read(_ sight: ClosedRange<Int>, of book: String, in verses: [[String]], on day: Int) {
        for chapter in sight.lowerBound / 1000...sight.upperBound / 1000 where verses.indices.contains(chapter - 1) {
            let name = "\(book).\(chapter)"
            if chapters[day]?.contains(name) == true { continue }
            // A verse this edition leaves out is empty.
            let all = verses[chapter - 1].indices.filter { !verses[chapter - 1][$0].isEmpty }.map { $0 + 1 }
            let seen = begun[name, default: []].union(all.filter { sight.contains(chapter * 1000 + $0) })
            if seen.isSuperset(of: all) {
                chapters[day, default: []].insert(name)
                begun[name] = nil
            } else if !seen.isEmpty {
                begun[name] = seen
            }
        }
    }

    /// The day's changes of mind count as one, unless that would undo an appointment already kept.
    mutating func change(to goal: Goal, on day: Int) {
        let before = self
        replace(with: goal, on: day)
        if before.isKept(on: day), !isKept(on: day) {
            changes = before.changes + [Change(day: max(day, before.changes.last!.day), goal: goal)]
        }
    }

    private mutating func replace(with goal: Goal, on day: Int) {
        // The phone's date can go back: a change never comes before the one it follows.
        let day = max(day, changes.last!.day)
        if changes.last!.day == day {
            if changes.count == 1 {
                changes[0].goal = goal
                return
            }
            changes.removeLast()
        }
        if changes.last!.goal != goal { changes.append(Change(day: day, goal: goal)) }
    }

    /// Two devices of the same reader. Nothing read on either is lost.
    static func merging(_ local: Habit, _ base: Habit?, _ server: Habit) -> Habit {
        var merged = local
        if let base {
            if local.changes == base.changes { merged.changes = server.changes }
        } else if server.changes[0].day <= local.changes[0].day {
            // The longer history, with the appointments kept in it.
            merged.changes = server.changes
        }
        // shortcut: the same day read on two devices counts as the longer of the two, keep each device's own time to add them.
        merged.seconds.merge(server.seconds, uniquingKeysWith: max)
        merged.chapters.merge(server.chapters) { $0.union($1) }
        merged.begun.merge(server.begun) { $0.union($1) }
        // A chapter one of the two was in the middle of, and is not any more, has been finished.
        for name in base?.begun.keys.map({ $0 }) ?? [] where local.begun[name] == nil || server.begun[name] == nil {
            merged.begun[name] = nil
        }
        return merged
    }

    func streak(on today: Int) -> Int { walk(to: today).streak }

    /// The longest streak so far: what it earned stays when the streak breaks.
    func best(on today: Int) -> Int { walk(to: today).best }

    /// Whether the appointment that is open today has been kept already.
    func isKept(on today: Int) -> Bool { walk(to: today).isKept }

    /// The next day there is still something to read for.
    func next(on today: Int) -> Int {
        let open = walk(to: today)
        return open.isKept ? open.due + goal.every : open.due
    }

    private func walk(to today: Int) -> (streak: Int, best: Int, due: Int, isKept: Bool) {
        var streak = 0, best = 0
        var last = changes[0].day - 1
        var due = changes[0].day
        var index = 0
        while true {
            // A new goal can bring the appointment closer, never put it off.
            while index + 1 < changes.count, changes[index + 1].day <= min(due, today) {
                index += 1
                due = min(due, changes[index].day + changes[index].goal.every)
            }
            let isKept = (last + 1...due).contains { isEnough($0) }
            if isKept { streak += 1 }
            best = max(best, streak)
            if due >= today { return (streak, best, due, isKept) }
            if !isKept { streak = 0 }
            last = due
            due += changes[index].goal.every
        }
    }

    private func isEnough(_ day: Int) -> Bool {
        let now = changes.lastIndex { $0.day <= day } ?? 0
        // On the day of a change the old goal will do as well: asking for more must not undo what was just kept.
        let first = changes.firstIndex { $0.day == day }.map { max($0 - 1, 0) } ?? now
        return changes[first...now].contains { change in
            if let count = change.goal.chapters { return (chapters[day]?.count ?? 0) >= count }
            return (seconds[day] ?? 0) >= Double(change.goal.minutes * 60)
        }
    }
}

nonisolated extension Habit {
    /// Profiles written before chapters were counted have no such keys.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        changes = try values.decode([Change].self, forKey: .changes)
        seconds = try values.decode([Int: Double].self, forKey: .seconds)
        chapters = try values.decodeIfPresent([Int: Set<String>].self, forKey: .chapters) ?? [:]
        begun = try values.decodeIfPresent([String: Set<Int>].self, forKey: .begun) ?? [:]
        // Any of these would stop the app every time it opens.
        guard !changes.isEmpty, changes.allSatisfy(\.isSound), zip(changes, changes.dropFirst()).allSatisfy({ $0.day <= $1.day }),
              seconds.values.allSatisfy({ (0...1e9).contains($0) }) else {
            throw DecodingError.dataCorruptedError(forKey: .changes, in: values, debugDescription: "Out of range")
        }
    }
}
