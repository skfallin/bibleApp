import Foundation
import Testing
import UserNotifications
@testable import Bibbia

struct ReminderTests {
    private let rome = TimeZone(identifier: "Europe/Rome")!
    private func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private func days(_ habit: Habit, _ now: Date) -> [Int] {
        Reminders.dates(habit, now: now, in: rome).prefix(3).map { $0.day! }
    }

    @Test func comesAtTheChosenTimeAndInterval() {
        let now = at("2027-03-10T10:00:00Z")
        let habit = Habit(goal: Goal(every: 3, hour: 21, minute: 30), from: Day.of(now, in: rome))
        #expect(days(habit, now) == [10, 13, 16])
        let first = Reminders.dates(habit, now: now, in: rome)[0]
        #expect(first == DateComponents(year: 2027, month: 3, day: 10, hour: 21, minute: 30))
        // Half past nine in Rome has passed.
        #expect(days(habit, at("2027-03-10T20:30:00Z")) == [13, 16, 19])
        #expect(days(habit, at("2027-03-10T20:29:00Z")) == [10, 13, 16])
    }

    @Test func doesNotComeWhenAlreadyRead() {
        let now = at("2027-03-10T10:00:00Z")
        let today = Day.of(now, in: rome)
        var habit = Habit(goal: Goal(every: 3, minutes: 5), from: today)
        habit.add(300, on: today)
        #expect(days(habit, now) == [13, 16, 19])
        // Read on a pause day: the appointment it was for is kept too.
        habit.add(300, on: today + 1)
        #expect(days(habit, now.addingTimeInterval(86400)) == [16, 19, 22])
    }

    @Test func daysToWaitKeepTheTimeOfTheClock() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = rome
        // The clocks go forward in the night.
        let now = at("2027-03-27T20:00:00Z")
        #expect(Reminders.Wait.tenMinutes.date(from: now, in: calendar) == at("2027-03-27T20:10:00Z"))
        #expect(Reminders.Wait.fiveHours.date(from: now, in: calendar) == at("2027-03-28T01:00:00Z"))
        #expect(Reminders.Wait.tomorrow.date(from: now, in: calendar) == at("2027-03-28T19:00:00Z"))
    }

    @Test func theNoticeCarriesItsPassage() throws {
        let mark = Mark(version: .riveduta, book: "JHN", start: Spot(verse: 3016, word: 2), end: Spot(verse: 3016, word: 5),
                        shape: .underline, ink: .black)
        let date = Date.now.addingTimeInterval(3600)
        let request = try Reminders.request(for: mark, called: "Giovanni 3,16", text: "16 Poiché", at: date)
        #expect(Reminders.mark(in: request) == mark)
        #expect(request.content.body == "Poiché")
        let next = try #require((request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate())
        #expect(abs(next.timeIntervalSince(date)) < 1)
        // An appointment opens nothing.
        #expect(Reminders.mark(in: UNNotificationRequest(identifier: "appointment-0", content: request.content, trigger: nil)) == nil)
    }
}
