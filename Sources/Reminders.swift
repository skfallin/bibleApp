import Foundation
import Observation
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
        // Those for the marked passages stay.
        center.removePendingNotificationRequests(withIdentifiers: appointments)
        guard let habit else { return }
        let content = UNMutableNotificationContent()
        content.title = "È il momento di leggere"
        content.body = "\(habit.goal.chapters == 1 ? "Basta" : "Bastano") \(habit.goal.amount) per l’appuntamento di oggi."
        content.sound = .default
        for (index, date) in dates(habit, now: .now).enumerated() {
            let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
            center.add(UNNotificationRequest(identifier: appointments[index], content: content, trigger: trigger))
        }
    }

    private static let appointments = (0..<ahead).map { "appointment-\($0)" }

    /// Takes away the appointments already on the lock screen, once the book is open.
    /// A passage to go back to waits there until it is opened.
    static func clear() { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: appointments) }

    // MARK: Going back to a passage

    /// How long to wait before going back to it.
    enum Wait: String, CaseIterable {
        case tenMinutes = "Tra 10 minuti", halfHour = "Tra mezz’ora", hour = "Tra 1 ora", fiveHours = "Tra 5 ore"
        case tomorrow = "Domani", threeDays = "Tra 3 giorni", week = "Tra una settimana", month = "Tra un mese"

        /// Days keep the time of the clock, also when it changes in between.
        func date(from now: Date, in calendar: Calendar = .current) -> Date {
            let (unit, count): (Calendar.Component, Int) = switch self {
            case .tenMinutes: (.minute, 10)
            case .halfHour: (.minute, 30)
            case .hour: (.hour, 1)
            case .fiveHours: (.hour, 5)
            case .tomorrow: (.day, 1)
            case .threeDays: (.day, 3)
            case .week: (.day, 7)
            case .month: (.month, 1)
            }
            return calendar.date(byAdding: unit, value: count, to: now)!
        }
    }

    private static let passage = "passage-"

    /// One for each mark: choosing again moves it. The mark goes along, so that the notice opens it by itself.
    static func request(for mark: Mark, called name: String, text: String, at date: Date) throws -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Torna a \(name)"
        // The title already has the number of the verse.
        content.body = String(text.drop { $0.isNumber || $0.isWhitespace })
        content.sound = .default
        content.userInfo = ["mark": try JSONEncoder().encode(mark)]
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return UNNotificationRequest(identifier: passage + mark.id.uuidString, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }

    static func mark(in request: UNNotificationRequest) -> Mark? {
        guard request.identifier.hasPrefix(passage), let data = request.content.userInfo["mark"] as? Data else { return nil }
        return try? JSONDecoder().decode(Mark.self, from: data)
    }

    static func forget(_ id: Mark.ID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [passage + id.uuidString])
    }

    /// When each passage comes back.
    static var passages: [Mark.ID: Date] {
        get async {
            var all: [Mark.ID: Date] = [:]
            for request in await UNUserNotificationCenter.current().pendingNotificationRequests() where request.identifier.hasPrefix(passage) {
                guard let id = UUID(uuidString: String(request.identifier.dropFirst(passage.count))) else { continue }
                all[id] = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            }
            return all
        }
    }

    /// Drops those of the marks that are gone.
    static func keep(_ ids: Set<Mark.ID>) async {
        for id in await passages.keys where !ids.contains(id) { forget(id) }
    }
}

/// Hears the taps on the notices.
@Observable final class Notices: NSObject, UNUserNotificationCenterDelegate {
    /// The passage a notice asks to open.
    var mark: Mark?

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier, let mark = Reminders.mark(in: response.notification.request) {
            self.mark = mark
        }
        done()
    }

    /// Ten minutes later one may still be reading: a passage shows itself over the book, an appointment has no need to.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done(Reminders.mark(in: notification.request) == nil ? [] : [.banner, .list, .sound])
    }
}
