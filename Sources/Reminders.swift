import UserNotifications

/// The notices for the coming appointments. They are written again whenever something changes,
/// so an appointment that has already been kept has none.
nonisolated enum Reminders {
    // shortcut: thirty appointments ahead (iOS holds 64), enough unless the app stays closed for a month or more.
    static let ahead = 30

    /// Dates with no time zone: nine in the evening stays nine wherever the phone is, clock changes included.
    static func dates(_ habit: Habit, now: Date, in zone: TimeZone = .current) -> [DateComponents] {
        let goal = habit.goal
        let today = Day.of(now, in: zone)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let time = calendar.dateComponents([.hour, .minute], from: now)
        var day = habit.next(on: today)
        if day == today, (time.hour!, time.minute!) >= (goal.hour, goal.minute) { day += goal.every }
        return (0..<ahead).map {
            var date = Day.components(day + $0 * goal.every)
            date.hour = goal.hour
            date.minute = goal.minute
            return date
        }
    }

    static var isAllowed: Bool? {
        get async {
            switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
            case .notDetermined: nil
            case .denied: false
            default: true
            }
        }
    }

    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// `habit` is nil when reminders are off.
    static func plan(_ habit: Habit?) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard let habit else { return }
        let content = UNMutableNotificationContent()
        content.title = "È il momento di leggere"
        content.body = "\(habit.goal.chapters == 1 ? "Basta" : "Bastano") \(habit.goal.amount) per l’appuntamento di oggi."
        content.sound = .default
        for (index, date) in dates(habit, now: .now).enumerated() {
            let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
            center.add(UNNotificationRequest(identifier: "appointment-\(index)", content: content, trigger: trigger))
        }
    }

    /// Takes away the notices already on the lock screen, once the book is open.
    static func clear() { UNUserNotificationCenter.current().removeAllDeliveredNotifications() }
}
