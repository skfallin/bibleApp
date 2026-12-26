import Foundation
import Testing
@testable import Bibbia

struct HabitTests {
    private func habit(every: Int, minutes: Int = 10, read days: [Int] = []) -> Habit {
        var habit = Habit(goal: Goal(every: every, minutes: minutes), from: 100)
        for day in days { habit.add(Double(minutes * 60), on: day) }
        return habit
    }

    @Test func pauseDaysDoNotBreakTheStreak() {
        let habit = habit(every: 3, read: [100, 103, 106])
        #expect(habit.streak(on: 106) == 3)
        #expect(habit.streak(on: 108) == 3)
        // Day 109 is the appointment, and there is time until it ends.
        #expect(habit.streak(on: 109) == 3)
        #expect(habit.streak(on: 110) == 0)
    }

    @Test func aFirstDayAlreadyLateLastsUntilMidnight() {
        let evening = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: .now)!
        let morning = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now)!
        let habit = Habit(goal: Goal(every: 3, minutes: 10), from: Day.of(evening))
        #expect(habit.opening(at: evening).hasPrefix("Comincia oggi, hai fino a mezzanotte"))
        #expect(habit.opening(at: morning).hasPrefix("Comincia oggi alle 21:00"))
    }

    @Test func theProfileSaysWhereYouAre() {
        var habit = habit(every: 3)
        #expect(habit.status(on: 100) == "Oggi: 0 di 10 minuti")
        #expect(habit.streakText(on: 100) == "La serie comincia dal prossimo appuntamento")
        habit.add(600, on: 100)
        #expect(habit.status(on: 100).hasPrefix("Prossimo: "))
        #expect(habit.streakText(on: 100) == "1 appuntamento mantenuto")
        habit.add(90, on: 101)
        #expect(habit.status(on: 101) == "Oggi: 1 di 10 minuti")
    }

    @Test func readingEarlyKeepsTheAppointmentOnce() {
        let habit = habit(every: 3, read: [100, 101, 102])
        #expect(habit.streak(on: 102) == 2)
        #expect(habit.isKept(on: 102))
        #expect(habit.next(on: 102) == 106)
    }

    @Test func aMissStartsAgainFromZero() {
        let habit = habit(every: 1, read: [100, 101, 103])
        #expect(habit.streak(on: 101) == 2)
        #expect(habit.streak(on: 102) == 2)
        #expect(habit.streak(on: 103) == 1)
        #expect(habit.next(on: 102) == 102)
    }

    @Test func minutesAddUpWithinADayOnly() {
        var habit = habit(every: 1)
        habit.add(300, on: 100)
        #expect(!habit.isKept(on: 100))
        habit.add(299, on: 100)
        #expect(!habit.isKept(on: 100))
        habit.add(1, on: 100)
        #expect(habit.isKept(on: 100))
        habit.add(300, on: 101)
        #expect(!habit.isKept(on: 101))
    }

    @Test func aNewGoalKeepsTheStreak() {
        var habit = habit(every: 1, read: [100, 101, 102])
        habit.change(to: Goal(every: 3, minutes: 20), on: 102)
        #expect(habit.streak(on: 102) == 3)
        #expect(habit.next(on: 102) == 105)
        #expect(habit.streak(on: 105) == 3)
        habit.add(600, on: 105)
        #expect(!habit.isKept(on: 105))
        habit.add(600, on: 105)
        #expect(habit.streak(on: 105) == 4)
    }

    @Test func aNewGoalCanBringTheAppointmentCloserButNotPutItOff() {
        var weekly = habit(every: 7, read: [100])
        weekly.change(to: Goal(every: 1), on: 102)
        #expect(weekly.next(on: 102) == 103)
        var daily = habit(every: 1, read: [100])
        daily.change(to: Goal(every: 7), on: 101)
        #expect(daily.next(on: 101) == 101)
        #expect(daily.streak(on: 102) == 0)
    }

    @Test func changesOfTheSameDayCountAsOne() {
        var habit = habit(every: 7, read: [100])
        let before = habit
        habit.change(to: Goal(every: 1), on: 102)
        habit.change(to: Goal(every: 7), on: 102)
        #expect(habit == before)
        habit.change(to: Goal(every: 2), on: 90)
        #expect(habit.goal.every == 2)
    }

    @Test func monthsAwayStartAgain() {
        let habit = habit(every: 1, read: [100])
        #expect(habit.streak(on: 900) == 0)
        #expect(habit.next(on: 900) == 900)
        // The phone's date can also be earlier than the first day.
        #expect(habit.next(on: 90) == 100 || habit.isKept(on: 90))
    }

    @Test func daysFollowTheCalendarAcrossClockChangesAndTimeZones() throws {
        let rome = try #require(TimeZone(identifier: "Europe/Rome"))
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let date = { try #require(ISO8601DateFormatter().date(from: $0)) }
        // The clocks go forward on 28 March 2027 and back on 31 October.
        #expect(Day.of(try date("2027-03-27T22:59:00Z"), in: rome) + 1 == Day.of(try date("2027-03-27T23:01:00Z"), in: rome))
        #expect(Day.of(try date("2027-03-28T21:59:00Z"), in: rome) == Day.of(try date("2027-03-27T23:01:00Z"), in: rome))
        #expect(Day.of(try date("2027-10-30T22:01:00Z"), in: rome) == Day.of(try date("2027-10-31T22:59:00Z"), in: rome))
        let evening = try date("2027-06-10T20:00:00Z")
        #expect(Day.of(evening, in: tokyo) == Day.of(evening, in: rome) + 1)
        #expect(Day.components(Day.of(evening, in: rome)) == DateComponents(year: 2027, month: 6, day: 10))
    }

    @Test func aChapterIsFinishedWhenAllItsVersesWereSeen() {
        // The second chapter leaves its third verse out.
        let verses = [["a", "b", "c"], ["a", "b", "", "d"]]
        var habit = Habit(goal: Goal(every: 1, chapters: 1), from: 100)
        habit.read(1002...2001, of: "JOH", in: verses, on: 100)
        #expect(habit.status(on: 100) == "Oggi: 0 di 1 capitolo")
        #expect(!habit.isKept(on: 100))
        // The rest of it the day after.
        habit.read(1001...1001, of: "JOH", in: verses, on: 101)
        #expect(habit.chapters == [101: ["JOH.1"]])
        habit.read(2002...2004, of: "JOH", in: verses, on: 101)
        #expect(habit.chapters[101] == ["JOH.1", "JOH.2"])
        #expect(habit.isKept(on: 101))
        // The same chapter counts once a day, and again on another day only if read again.
        habit.read(2001...2004, of: "JOH", in: verses, on: 101)
        habit.read(2004...2004, of: "JOH", in: verses, on: 102)
        #expect(habit.chapters[101]?.count == 2 && habit.chapters[102] == nil)
    }

    @Test func fromMinutesToChaptersAndBack() {
        var habit = habit(every: 1, read: [100, 101])
        habit.change(to: Goal(every: 1, chapters: 2), on: 101)
        #expect(habit.streak(on: 101) == 2)
        habit.add(6000, on: 102)
        #expect(!habit.isKept(on: 102))
        habit.read(1001...2001, of: "JOH", in: [["a"], ["a"]], on: 102)
        #expect(habit.streak(on: 102) == 3)
    }

    @Test func theBestStreakSurvivesAMiss() {
        let habit = habit(every: 1, read: [100, 101, 102, 104])
        #expect(habit.streak(on: 104) == 1)
        #expect(habit.best(on: 104) == 3)
        #expect(habit.best(on: 900) == 3)
    }

    @Test func aNewGoalNeverUndoesWhatWasKept() {
        var habit = habit(every: 1, minutes: 5, read: [100])
        habit.change(to: Goal(every: 1, minutes: 20), on: 100)
        habit.change(to: Goal(every: 1, chapters: 3), on: 100)
        #expect(habit.streak(on: 100) == 1)
        #expect(habit.goal.chapters == 3)
        #expect(!habit.isKept(on: 101))
    }
}
