import Foundation

nonisolated struct Goal: Codable, Equatable {
    /// Days from one appointment to the next.
    var every = 1
    var minutes = 10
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
/// up to its own, and is kept when one of those days reaches the minutes of the goal.
/// Nothing is counted in advance: the streak always follows from what was read and what the goal was.
nonisolated struct Habit: Codable, Equatable {
    struct Change: Codable, Equatable {
        var day: Int
        var goal: Goal
    }

    private(set) var changes: [Change]
    private(set) var seconds: [Int: Double] = [:]

    init(goal: Goal, from day: Int) { changes = [Change(day: day, goal: goal)] }

    var goal: Goal { changes.last!.goal }

    mutating func add(_ time: Double, on day: Int) { seconds[day, default: 0] += time }

    /// The day's changes of mind count as one.
    mutating func change(to goal: Goal, on day: Int) {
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

    func streak(on today: Int) -> Int { walk(to: today).streak }

    /// Whether the appointment that is open today has been kept already.
    func isKept(on today: Int) -> Bool { walk(to: today).isKept }

    /// The next day there is still something to read for.
    func next(on today: Int) -> Int {
        let open = walk(to: today)
        return open.isKept ? open.due + goal.every : open.due
    }

    private func walk(to today: Int) -> (streak: Int, due: Int, isKept: Bool) {
        var streak = 0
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
            if due >= today { return (streak, due, isKept) }
            if !isKept { streak = 0 }
            last = due
            due += changes[index].goal.every
        }
    }

    private func isEnough(_ day: Int) -> Bool {
        guard let read = seconds[day] else { return false }
        let now = changes.lastIndex { $0.day <= day } ?? 0
        var minutes = changes[now].goal.minutes
        // On the day of a change either goal will do: asking for more must not undo what was just kept.
        if now > 0, changes[now].day == day { minutes = min(minutes, changes[now - 1].goal.minutes) }
        return read >= Double(minutes * 60)
    }
}
