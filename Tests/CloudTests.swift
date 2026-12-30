import CloudKit
import Foundation
import Testing
@testable import Bibbia

private func mark(_ verse: Int, _ words: ClosedRange<Int> = 0...1, note: String? = nil, at time: Double = 0) -> Mark {
    Mark(version: .riveduta, book: "JOH", start: Spot(verse: verse, word: words.lowerBound), end: Spot(verse: verse, word: words.upperBound),
         shape: .underline, ink: .red, date: Date(timeIntervalSinceReferenceDate: time), note: note)
}

/// One iPhone, without the network.
private struct Phone {
    let folder: URL
    let marks: Marks
    let profile: Profile
    let cloud: Cloud

    init(_ folder: URL = .temporaryDirectory.appending(path: UUID().uuidString)) {
        self.folder = folder
        marks = Marks(file: folder.appending(path: "Marks.json"))
        profile = Profile(file: folder.appending(path: "Profile.json"))
        cloud = Cloud(marks: marks, profile: profile, file: folder.appending(path: "Cloud.json"))
    }

    var saves: Set<CKRecord.ID> { Set(cloud.pending.compactMap { if case .saveRecord(let id) = $0 { id } else { nil } }) }
}

/// What iCloud would hold and hand to the others.
private final class Server {
    var records: [CKRecord.ID: CKRecord] = [:]

    /// Fetches, then sends what is left.
    func sync(_ phone: Phone) {
        phone.cloud.receive(Array(records.values))
        send(phone)
        #expect(phone.cloud.pending.isEmpty)
    }

    func send(_ phone: Phone) {
        let sent = phone.saves.compactMap(phone.cloud.record)
        for record in sent { records[record.recordID] = record }
        phone.cloud.sent(sent)
    }
}

struct CloudTests {
    @Test func withoutAnAccountNothingIsSaidToBeSafe() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(Cloud.Memory(account: "a")).write(to: folder.appending(path: "Cloud.json"))
        var cloud = Phone(folder).cloud
        #expect(cloud.backup == .saved)
        cloud.heard(.noAccount)
        #expect(cloud.backup == .off)
        // The app opens again, and iCloud does not answer.
        cloud = Phone(folder).cloud
        cloud.heard(.couldNotDetermine)
        #expect(cloud.backup == .off)
        // Terms to accept, or a password to type again.
        cloud.heard(.temporarilyUnavailable)
        #expect(cloud.backup == .off)
        // Signed in again, nobody knows yet as whom: not even the next time the app opens.
        cloud.heard(.available)
        #expect(cloud.backup == .waiting)
        cloud = Phone(folder).cloud
        cloud.heard(.available)
        #expect(cloud.backup == .waiting)
        cloud.confirmed("b")
        #expect(cloud.backup == .waiting)
        // An answer that comes once signed out again is worth nothing.
        cloud.heard(.noAccount)
        cloud.confirmed("a")
        #expect(cloud.backup == .off)
        cloud.heard(.available)
        #expect(cloud.backup == .waiting)
        cloud.confirmed("a")
        #expect(cloud.backup == .saved)
        cloud.heard(.temporarilyUnavailable)
        cloud.heard(.available, user: "a")
        #expect(cloud.backup == .saved)
        // Changed while the app was closed: it never saw anyone sign out.
        cloud.heard(.available, user: "b")
        #expect(cloud.backup == .waiting)
    }

    @Test func aFileWrittenBeforeTheAccountWasFollowedStillLoads() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"account":"a","isPaused":false,"marks":[],"tags":{}}"#.utf8).write(to: folder.appending(path: "Cloud.json"))
        #expect(Phone(folder).cloud.backup == .saved)
    }

    @Test func aNewIPhoneFindsEverything() {
        let server = Server(), old = Phone(), new = Phone()
        old.marks.change(to: [mark(3016, note: "Nota"), mark(3018)])
        old.profile.person.name = "Anna"
        old.profile.person.habit = Habit(goal: Goal(), from: 100)
        old.profile.person.habit.add(700, on: 100)
        #expect(!old.saves.contains(Cloud.profileID))
        old.profile.person.isReady = true
        server.sync(old)
        server.sync(new)
        #expect(Set(new.marks.all.map(\.id)) == Set(old.marks.all.map(\.id)) && new.marks.all.contains { $0.note == "Nota" })
        #expect(new.profile.person == old.profile.person)
    }

    @Test func firstRunDoneBeforeICloudAnswersKeepsTheOldHistory() {
        let server = Server(), old = Phone(), new = Phone()
        for (phone, name, day) in [(old, "Anna", 100), (new, "", 200)] {
            phone.profile.person = Person(name: name, habit: Habit(goal: Goal(), from: day), isReady: true)
            phone.profile.person.habit.add(700, on: day)
        }
        server.sync(old)
        server.sync(new)
        #expect(new.profile.person.name == "Anna")
        #expect(new.profile.person.habit.changes[0].day == 100)
        #expect(new.profile.person.habit.seconds == [100: 700, 200: 700])
    }

    @Test func changesAndRemovalsReachTheOthers() throws {
        let server = Server(), a = Phone(), b = Phone()
        let one = mark(3016), two = mark(3018)
        a.marks.change(to: [one, two])
        server.sync(a)
        server.sync(b)
        a.marks.remove([one.id])
        let sheet = try Sheets.keep(Data("Da B".utf8))
        b.marks.write(sheet, for: Entry([two]), replacing: [])
        server.sync(a)
        server.sync(b)
        server.sync(a)
        #expect(a.marks.all == b.marks.all && a.marks.all.map(\.sheets) == [[sheet]])
    }

    @Test func aNoteWrittenElsewhereOutlivesTheRemoval() throws {
        let server = Server(), a = Phone(), b = Phone(), one = mark(3016)
        a.marks.change(to: [one])
        server.sync(a)
        server.sync(b)
        let sheet = try Sheets.keep(Data("Da B".utf8))
        b.marks.write(sheet, for: Entry([one]), replacing: [])
        a.marks.remove([one.id])
        server.sync(a)
        server.sync(b)
        server.sync(a)
        #expect(a.marks.all.map(\.sheets) == [[sheet]] && a.marks.all == b.marks.all)
    }

    @Test func aRemovalNeverReachesICloudUnseen() throws {
        let server = Server(), a = Phone(), b = Phone(), one = mark(3016), id = Cloud.id(one.id)
        a.marks.change(to: [one])
        server.sync(a)
        server.sync(b)
        let sheet = try Sheets.keep(Data("Da B".utf8))
        b.marks.write(sheet, for: Entry([one]), replacing: [])
        server.sync(b)
        a.marks.remove([one.id])
        // A save, which iCloud turns down when the record has changed, and never a deletion.
        #expect(a.cloud.pending == [.saveRecord(id)] && a.cloud.record(id) != nil)
        a.cloud.receive([try #require(server.records[id])])
        #expect(a.marks.all.map(\.sheets) == [[sheet]] && a.cloud.pending.isEmpty)
    }

    @Test func aMarkTakenOutCanComeBack() {
        let server = Server(), a = Phone(), b = Phone(), one = mark(3016)
        a.marks.change(to: [one])
        server.sync(a)
        server.sync(b)
        a.marks.change(to: [])
        server.sync(a)
        server.sync(b)
        #expect(b.marks.all.isEmpty)
        a.marks.change(to: [one])
        server.sync(a)
        server.sync(b)
        #expect(b.marks.all == [one])
        // Drawn and undone before it was sent, it is nobody's business.
        #expect(a.cloud.record(Cloud.id(UUID())) == nil)
    }

    @Test func theSameVerseMarkedOnTwoPhonesIsOneMark() {
        let server = Server(), a = Phone(), b = Phone()
        a.marks.change(to: [mark(3016, 0...3, note: "A", at: 1)])
        b.marks.change(to: [mark(3016, 3...6, note: "B", at: 2)])
        for _ in 0..<2 {
            server.sync(a)
            server.sync(b)
        }
        #expect(a.marks.all == b.marks.all && a.marks.all.count == 1)
        #expect(a.marks.all[0].note == "A\nB" && a.marks.all[0].start.word == 0 && a.marks.all[0].end.word == 6)
    }

    @Test func aLostFileIsNotARemoval() throws {
        let server = Server(), a = Phone(), kept = mark(3016)
        a.marks.change(to: [kept])
        server.sync(a)
        #expect(Phone(a.folder).cloud.memory.marks == [kept.id: kept])
        try Data("{".utf8).write(to: a.folder.appending(path: "Marks.json"))
        let again = Phone(a.folder)
        #expect(again.marks.all.isEmpty && again.cloud.pending.isEmpty)
        server.sync(again)
        #expect(again.marks.all == [kept])
    }

    @Test func aLostFileIsNotARemovalTheNextTimeEither() throws {
        let server = Server(), a = Phone(), kept = mark(3016), new = mark(3018)
        a.marks.change(to: [kept])
        server.sync(a)
        try Data("{".utf8).write(to: a.folder.appending(path: "Marks.json"))
        // Closed before iCloud answers, with something new drawn.
        Phone(a.folder).marks.change(to: [new])
        let again = Phone(a.folder)
        #expect(again.saves == [Cloud.id(new.id)])
        server.sync(again)
        #expect(Set(again.marks.all.map(\.id)) == [kept.id, new.id])
    }

    @Test func aFileReadAtLastIsSaved() throws {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        // A folder in its place cannot be read, like a file on a locked iPhone.
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        let store = Store<[Int]>(file: file)
        #expect(store.load() == nil && !store.canSave)
        store.save([])
        #expect(!store.isSaved)
        try FileManager.default.removeItem(at: file)
        try Data("[1]".utf8).write(to: file)
        #expect(store.load() == [1] && store.isSaved)
    }

    @Test func theBackupIsNotSaidToBeSavedBeforeItIs() {
        let phone = Phone()
        #expect(phone.cloud.backup == .waiting)
        phone.marks.change(to: [mark(3016)])
        Server().sync(phone)
        // Everything is sent, yet no account has answered.
        #expect(phone.cloud.pending.isEmpty && phone.cloud.backup == .waiting)
    }

    @Test func whatCannotBeReadIsLeftAlone() {
        let phone = Phone(), one = mark(3016)
        phone.marks.change(to: [one])
        let bad = CKRecord(recordType: "Mark", recordID: Cloud.id(one.id))
        bad.encryptedValues["data"] = Data("{\"shape\":\"star\"}".utf8)
        #expect(phone.cloud.receive([bad]) == [bad.recordID] && phone.marks.all == [one])
        var unsound = one
        unsound.start.verse = -1
        bad.encryptedValues["data"] = try? JSONEncoder().encode(unsound)
        #expect(phone.cloud.receive([bad]) == [bad.recordID] && phone.marks.all == [one])
    }

    @Test func marksLeftUnreadComeBackWithANewVersionOfTheBible() throws {
        let phone = Phone(), known = mark(3016, note: "Nuova"), missed = mark(3018)
        func record(_ mark: Mark) throws -> CKRecord {
            let record = CKRecord(recordType: "Mark", recordID: Cloud.id(mark.id))
            record.encryptedValues["data"] = try JSONEncoder().encode(mark)
            return record
        }
        phone.cloud.receive([try record(known)])
        #expect(phone.cloud.memory.versions == nil)
        var old = known
        old.note = "Vecchia"
        phone.cloud.catchUp(with: [try record(old), try record(missed)])
        #expect(Set(phone.marks.all.map(\.id)) == [known.id, missed.id] && phone.marks.all.contains { $0.note == "Nuova" })
        #expect(phone.cloud.pending.isEmpty)
        #expect(Phone(phone.folder).cloud.memory.versions == Version.allCases.map(\.rawValue))
    }

    @Test func notesChangedOnBothSidesAreBothKept() {
        let base = mark(3016, note: "Prima")
        var local = base, server = base
        local.note = "Qui"
        server.note = "Là"
        server.ink = .blue
        let merged = Mark.merging(local, base, server)
        #expect(merged?.note == "Là\nQui" && merged?.ink == .blue)
        #expect(Mark.merging(merged, server, server) == merged)
    }

    @Test func pagesWrittenOnBothSidesAreBothKept() {
        let old = UUID(), here = UUID(), there = UUID()
        var base = mark(3016)
        base.sheets = [old]
        var local = base, server = base
        local.sheets = [here]
        #expect(Mark.merging(local, base, server)?.sheets == [here])
        server.sheets = [there]
        #expect(Mark.merging(local, base, server)?.sheets == [there, here])
        local.sheets = nil
        #expect(Mark.merging(local, base, server)?.sheets == [there])
    }

    @Test func aPageTravelsAsAFileAndWaitsForIt() throws {
        let phone = Phone(), sheet = try Sheets.keep(Data("Pagina".utf8)), away = UUID()
        var one = mark(3016)
        one.sheets = [sheet]
        phone.marks.change(to: [one])
        let record = try #require(phone.cloud.record(Cloud.id(one.id)))
        #expect((record["sheets"] as? [CKAsset])?.count == 1)
        record["sheetNames"] = [away.uuidString]
        phone.cloud.receive([record])
        #expect(try Data(contentsOf: Sheets.file(away)) == Data("Pagina".utf8))
        one.sheets = [UUID()]
        phone.marks.change(to: [one])
        #expect(phone.cloud.record(Cloud.id(one.id)) == nil)
    }

    /// A mark with a page of notes, on the phone and in iCloud.
    private func noted(_ phone: Phone, _ server: Server) throws -> (mark: Mark, record: CKRecord) {
        var one = mark(3016)
        one.sheets = [try Sheets.keep(Data("Pagina".utf8))]
        phone.marks.change(to: [one])
        server.sync(phone)
        return (one, try #require(server.records[Cloud.id(one.id)]))
    }

    @Test func aBuildThatKnowsNoPagesTakesNoneAway() throws {
        let server = Server(), phone = Phone(), (one, record) = try noted(phone, server)
        var old = one
        (old.sheets, old.ink) = (nil, .blue)
        record.encryptedValues["data"] = try JSONEncoder().encode(old)
        phone.cloud.receive([record])
        #expect(phone.marks.all.map(\.sheets) == [one.sheets] && phone.marks.all[0].ink == .blue)
        // It goes back whole.
        #expect(phone.saves == [record.recordID])
        server.sync(phone)
        // Rubbed out there, where the note could not be seen.
        let again = try #require(server.records[record.recordID])
        again.encryptedValues["data"] = Data("null".utf8)
        phone.cloud.receive([again])
        #expect(phone.marks.all.map(\.sheets) == [one.sheets] && phone.marks.all[0].shape == .note)
        // Taken out by a build that knows them, it goes.
        server.sync(phone)
        let other = Phone()
        server.sync(other)
        other.marks.remove([one.id])
        server.sync(other)
        server.sync(phone)
        #expect(phone.marks.all.isEmpty)
    }

    @Test func aMarkWhosePageDidNotComeIsAskedForAgain() throws {
        let server = Server(), phone = Phone(), (one, record) = try noted(phone, server), away = UUID()
        let files = record["sheets"] as? [CKAsset]
        var theirs = one
        theirs.sheets = [away]
        record.encryptedValues["data"] = try JSONEncoder().encode(theirs)
        record["sheetNames"] = [away.uuidString]
        record["sheets"] = nil
        #expect(phone.cloud.receive([record]) == [record.recordID])
        #expect(phone.marks.all == [one] && phone.cloud.missing == [record.recordID])
        // Changed here meanwhile, it waits: sent now, it would be refused without end.
        phone.marks.change(to: [{ var mark = one; mark.ink = .blue; return mark }()])
        #expect(phone.saves == [record.recordID] && phone.cloud.record(record.recordID) == nil)
        // Also the next time the app opens.
        #expect(Phone(phone.folder).cloud.missing == [record.recordID])
        record["sheets"] = files
        #expect(phone.cloud.receive([record]).isEmpty)
        #expect(phone.marks.all.map(\.sheets) == [[away]] && phone.marks.all[0].ink == .blue && phone.cloud.missing.isEmpty)
        #expect(phone.cloud.record(record.recordID) != nil)
        // Names that are not pages are no note.
        let other = UUID(), odd = CKRecord(recordType: "Mark", recordID: Cloud.id(other))
        var plain = mark(3017)
        plain.id = other
        odd.encryptedValues["data"] = try JSONEncoder().encode(plain)
        odd["sheetNames"] = ["x"]
        phone.cloud.receive([odd])
        #expect(phone.marks.all.first { $0.id == other }?.sheets == .some(nil))
    }

    @Test func aGoalChangedOnOnePhoneStaysChanged() {
        var base = Person(habit: Habit(goal: Goal(), from: 100), isReady: true)
        base.reminders = true
        var local = base, server = base
        local.habit.change(to: Goal(every: 3), on: 110)
        local.habit.add(60, on: 110)
        server.reminders = false
        server.habit.add(90, on: 110)
        let merged = Person.merging(local, base, server)
        #expect(merged.habit.goal.every == 3 && !merged.reminders && merged.habit.seconds[110] == 90)
    }
}
