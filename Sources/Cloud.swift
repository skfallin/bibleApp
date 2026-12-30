import CloudKit
import Observation
import UIKit

/// Keeps marks and profile the same on every iPhone of the reader, in their own iCloud. The files on the device
/// come first: without an account the app works the same, and nothing is ever taken away because iCloud is.
@Observable final class Cloud {
    /// How the copy in iCloud is doing, for the reader.
    enum Backup { case off, paused, full, waiting, saved }

    /// What the server had when it was last heard. The difference from what is on the device is what there is to send.
    nonisolated struct Memory: Codable {
        var state: CKSyncEngine.State.Serialization?
        var account: String?
        /// The reader deleted the app's data from the iCloud settings: nothing is sent until they sign in again.
        var isPaused = false
        /// The iPhone has no iCloud account, or keeps it from this app. Kept: the engine says it only once.
        /// Optional, for the files written before it was there.
        var isSignedOut: Bool?
        /// Someone signed in: until iCloud says who, and that the copy is still there, it may not be. Optional, as above.
        var isUnconfirmed: Bool?
        var marks: [Mark.ID: Mark] = [:]
        var profile: Person?
        /// CloudKit's own fields of each record, to tell whether someone else has written it since.
        var tags: [String: Data] = [:]
        /// The versions of the Bible the app had when it last looked at every record. Optional, as above.
        var versions: [String]?
        /// Records whose pages of notes did not come with them. iCloud hands out each once: these are to be asked for.
        /// Optional, as above.
        var awaited: Set<String>?

        mutating func forget() {
            marks = [:]
            awaited = nil
            profile = nil
            tags = [:]
        }
    }

    nonisolated static let zone = CKRecordZone.ID(zoneName: "Bibbia")
    private static let versions = Version.allCases.map(\.rawValue)
    nonisolated static let profileID = CKRecord.ID(recordName: "profile", zoneID: zone)

    @ObservationIgnored private let marks: Marks
    @ObservationIgnored private let profile: Profile
    @ObservationIgnored private let store: Store<Memory>
    private(set) var memory = Memory()
    @ObservationIgnored private var engine: CKSyncEngine?
    @ObservationIgnored private let container = CKContainer(identifier: "iCloud.com.skfallin.bibbia")
    private var isFull = false
    /// Grows with all that is learnt about the account: an answer asked for before is out of date.
    @ObservationIgnored private var news = 0
    /// Grows with each record that comes without its pages.
    @ObservationIgnored private var gaps = 0
    @ObservationIgnored private var isCollecting = false

    var backup: Backup {
        if memory.isSignedOut == true { return .off }
        if memory.isPaused { return .paused }
        // Before the first answer there is no account to have saved anything in.
        if memory.account != nil, memory.isUnconfirmed != true, pending.isEmpty { return .saved }
        return isFull ? .full : .waiting
    }

    init(marks: Marks, profile: Profile, file: URL = .applicationSupportDirectory.appending(path: "Cloud.json")) {
        self.marks = marks
        self.profile = profile
        store = Store(file: file)
        remember()
    }

    /// False until everything on the device has been read: what is not there yet is not something taken out.
    @discardableResult private func remember() -> Bool {
        guard marks.isLoaded, profile.isLoaded else { return false }
        if store.canSave { return true }
        memory = store.load() ?? Memory()
        // A file gone missing or unreadable is not a reader who took everything out: iCloud gives it back.
        if !marks.wasFound && !memory.marks.isEmpty || !profile.wasFound && memory.profile != nil {
            memory = Memory(isPaused: memory.isPaused, isSignedOut: memory.isSignedOut)
            // At once: the next time the app opens there may be a new file, with nothing in it.
            save()
        }
        return store.canSave
    }

    func start() {
        guard engine == nil, remember() else { return }
        engine = CKSyncEngine(.init(
            database: container.privateCloudDatabase,
            stateSerialization: memory.state, delegate: self))
        push()
    }

    /// The book is open: what the other devices did, if no notice of it came.
    func fetch() {
        start()
        guard let engine else { return }
        push()
        Task {
            try? await engine.fetchChanges()
            await confirm(engine)
            await catchUp()
            await collect()
        }
    }

    /// Those to ask for again: the pages of notes are not all here.
    var missing: Set<CKRecord.ID> {
        Set((memory.awaited ?? []).map { CKRecord.ID(recordName: $0, zoneID: Self.zone) }
            + marks.all.filter { !($0.sheets ?? []).allSatisfy(Sheets.isHere) }.map { Self.id($0.id) })
    }

    /// Asks for the records again, this time with their files. What does not come is for the next time the book opens.
    private func collect() async {
        // Whoever is already asking starts again if something else is found missing.
        guard !isCollecting else { return }
        isCollecting = true
        defer { isCollecting = false }
        while !missing.isEmpty, memory.account != nil, memory.isUnconfirmed != true, memory.isSignedOut != true, !memory.isPaused {
            let asked = news, before = gaps
            // shortcut: iCloud takes 400 at a time, the others wait for these.
            guard let found = try? await container.privateCloudDatabase.records(for: Array(missing.prefix(400))),
                  let user = try? await container.userRecordID().recordName, user == memory.account, asked == news else { return }
            // Something newer came in the meantime, without its pages too.
            guard before == gaps else { continue }
            let wanted = missing
            for (id, result) in found {
                if case .failure(let error as CKError) = result, error.code == .unknownItem { memory.awaited?.remove(id.recordName) }
            }
            receive(found.values.compactMap { try? $0.get() }.filter { wanted.contains($0.recordID) })
            // Only for what has come: sending the rest again would fail again, without end.
            if missing != wanted { push() }
            return
        }
    }

    /// iCloud hands out each record once, and an app without a version of the Bible leaves the marks made on it unread.
    /// With a new version all the records are looked at again.
    private func catchUp() async {
        guard memory.versions != Self.versions, memory.account != nil, memory.isUnconfirmed != true,
              memory.isSignedOut != true, !memory.isPaused else { return }
        let asked = news, database = container.privateCloudDatabase
        var records: [CKRecord] = [], token: CKServerChangeToken?, isMore = true
        while isMore {
            // Without all of them it is for the next time.
            guard let page = try? await database.recordZoneChanges(inZoneWith: Self.zone, since: token),
                  let found = try? page.modificationResultsByID.values.map({ try $0.get().record }) else { return }
            records += found
            token = page.changeToken
            isMore = page.moreComing
        }
        guard let user = try? await container.userRecordID().recordName, user == memory.account, asked == news else { return }
        catchUp(with: records)
    }

    /// Only what was never read: of the rest the engine may already know something newer.
    func catchUp(with records: [CKRecord]) {
        receive(records.filter { memory.tags[$0.recordID.recordName] == nil })
        memory.versions = Self.versions
        save()
    }

    /// Someone is looking at how the copy is doing: what is left goes now.
    func check() async {
        let asked = news
        if let status = try? await container.accountStatus() {
            let user = status == .available ? try? await container.userRecordID().recordName : nil
            if asked == news { heard(status, user: user) }
        }
        guard memory.isSignedOut != true, let engine else { return }
        // With nothing to send, only this finds out that the copy was deleted elsewhere.
        try? await engine.fetchChanges()
        push()
        try? await engine.sendChanges()
        await confirm(engine)
    }

    /// An account iCloud cannot tell about, or not until the reader signs in again, is as it was.
    func heard(_ status: CKAccountStatus, user: String? = nil) {
        switch status {
        case .available:
            // It may be someone else's, or the copy may have been deleted in the meantime.
            if memory.isSignedOut == true || user != nil && user != memory.account { memory.isUnconfirmed = true }
            memory.isSignedOut = false
        case .noAccount, .restricted: memory.isSignedOut = true
        case .couldNotDetermine, .temporarilyUnavailable: return
        @unknown default: return
        }
        news += 1
        save()
    }

    /// Asks iCloud whether the copy is still there and whose it is. Without an answer it stays to be confirmed.
    private func confirm(_ engine: CKSyncEngine) async {
        guard memory.isUnconfirmed == true, memory.isSignedOut != true, !memory.isPaused else { return }
        let asked = news
        var failure: CKError.Code?
        do { _ = try await container.privateCloudDatabase.recordZone(for: Self.zone) } catch {
            failure = (error as? CKError)?.code ?? .internalError
        }
        // Who it is comes last: had the account changed in between, the zone would be of the one before.
        guard let user = try? await container.userRecordID().recordName, user == memory.account, asked == news else { return }
        switch failure {
        case nil: break
        case .zoneNotFound: rebuild(engine)
        case .userDeletedZone: pause(engine)
        default: return
        }
        confirmed(user)
    }

    func confirmed(_ user: String) {
        guard user == memory.account, memory.isSignedOut != true else { return }
        memory.isUnconfirmed = false
        news += 1
        save()
    }

    /// The book closes: the time read goes now, not every ten seconds while reading.
    func leave() {
        guard let engine else { return }
        push()
        var task = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask { end() }
        Task {
            try? await engine.sendChanges()
            end()
        }
    }

    // MARK: Sending

    /// Everything that differs from what the server had.
    var pending: [CKSyncEngine.PendingRecordZoneChange] {
        guard !memory.isPaused else { return [] }
        let here = Set(marks.all.map(\.id))
        var changes = marks.all.filter { memory.marks[$0.id] != $0 }.map { CKSyncEngine.PendingRecordZoneChange.saveRecord(Self.id($0.id)) }
        // Emptied, not deleted: iCloud deletes without looking, even what another device has just written.
        // shortcut: the empty records stay, delete the old ones if they ever become thousands.
        changes += memory.marks.keys.filter { !here.contains($0) }.map { .saveRecord(Self.id($0)) }
        // Before the first run is over there is no profile, only its defaults.
        if profile.person.isReady, profile.person != memory.profile { changes.append(.saveRecord(Self.profileID)) }
        return changes
    }

    func push() {
        // The marks follow the zone, see makeZone.
        guard let engine, engine.state.pendingDatabaseChanges.isEmpty else { return }
        engine.state.add(pendingRecordZoneChanges: pending)
    }

    func record(_ id: CKRecord.ID) -> CKRecord? {
        let data: Data?
        var sheets: [UUID] = []
        if id == Self.profileID {
            data = try? JSONEncoder().encode(profile.person)
        } else {
            let mark = marks.all.first { Self.id($0.id) == id }
            // Neither here nor there: undone before it was sent.
            guard mark != nil || UUID(uuidString: id.recordName).flatMap({ memory.marks[$0] }) != nil else { return nil }
            data = try? JSONEncoder().encode(mark)
            sheets = mark?.sheets ?? []
            // iCloud told of a page before handing it over: sent now, the mark would take it away from there.
            // And without what iCloud has of it, it would be refused again.
            guard memory.awaited?.contains(id.recordName) != true, sheets.allSatisfy(Sheets.isHere) else { return nil }
        }
        guard let data else { return nil }
        let record = memory.tags[id.recordName].flatMap(Self.record(from:))
            ?? CKRecord(recordType: id == Self.profileID ? "Profile" : "Mark", recordID: id)
        record.encryptedValues["data"] = data
        if id != Self.profileID {
            // Beside the mark, whose own data cannot go over 1 MB. iCloud encrypts files by itself.
            record["sheets"] = sheets.isEmpty ? nil : sheets.map { CKAsset(fileURL: Sheets.file($0)) }
            record["sheetNames"] = sheets.isEmpty ? nil : sheets.map(\.uuidString)
        }
        return record
    }

    // MARK: Receiving

    /// Brings in what the server has. Returns the records this build cannot read, or not yet, left as they are.
    @discardableResult func receive(_ records: [CKRecord], deleted: [CKRecord.ID] = []) -> Set<CKRecord.ID> {
        var unread: Set<CKRecord.ID> = []
        let before = Dictionary(marks.all.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        var now = before
        var person = profile.person
        for record in records {
            if record.recordID == Self.profileID, let server = Self.content(Person.self, of: record) {
                person = Person.merging(person, memory.profile, server)
                memory.profile = server
            } else if let id = UUID(uuidString: record.recordID.recordName), let server = Self.content(Mark?.self, of: record),
                      server.map({ $0.isSound && $0.id == id }) ?? true {
                let names = record["sheetNames"] as? [String] ?? []
                for (name, sheet) in zip(names, record["sheets"] as? [CKAsset] ?? []) {
                    if let name = UUID(uuidString: name), let file = sheet.fileURL { Sheets.keep(file, as: name) }
                }
                var whole = server
                let sheets = names.compactMap(UUID.init(uuidString:))
                if server?.sheets == nil, !sheets.isEmpty {
                    // Written by a build that knows nothing of the pages: this one would have taken the names away too.
                    // What the server has is remembered as it is, so that the whole mark goes back there.
                    whole = server ?? memory.marks[id]?.undrawn
                    whole?.sheets = sheets
                }
                let merged = Mark.merging(now[id], memory.marks[id], whole), theirs = whole?.sheets ?? []
                guard (merged?.sheets ?? []).allSatisfy({ !theirs.contains($0) || Sheets.isHere($0) }) else {
                    memory.awaited = (memory.awaited ?? []).union([record.recordID.recordName])
                    gaps += 1
                    unread.insert(record.recordID)
                    continue
                }
                now[id] = merged
                memory.marks[id] = server
                memory.awaited?.remove(record.recordID.recordName)
            } else {
                unread.insert(record.recordID)
                continue
            }
            memory.tags[record.recordID.recordName] = Self.tag(of: record)
        }
        for id in deleted {
            if let id = UUID(uuidString: id.recordName) { now[id] = Mark.merging(now[id], memory.marks[id], nil) }
            forget(id)
        }
        if now != before { marks.receive(Array(now.values)) }
        if person != profile.person {
            let isNew = !profile.person.isReady
            profile.person = person
            // The reminders came with the profile, the permission of this iPhone did not.
            if isNew, person.reminders { Task { await Reminders.ask() } }
        }
        save()
        return unread
    }

    /// What was sent is now what the server has.
    func sent(_ records: [CKRecord]) {
        for record in records {
            if record.recordID == Self.profileID {
                memory.profile = Self.content(Person.self, of: record)
            } else if let id = UUID(uuidString: record.recordID.recordName), let mark = Self.content(Mark?.self, of: record) {
                memory.marks[id] = mark
            }
            memory.tags[record.recordID.recordName] = Self.tag(of: record)
        }
        save()
    }

    private func forget(_ id: CKRecord.ID) {
        memory.tags[id.recordName] = nil
        memory.awaited?.remove(id.recordName)
        if id == Self.profileID { memory.profile = nil }
        if let id = UUID(uuidString: id.recordName) { memory.marks[id] = nil }
    }

    private func save() {
        // Never ahead of the files: what they missed would look taken out the next time the app opens.
        if marks.isSaved, profile.isSaved { store.save(memory) }
    }

    // MARK: Records

    static func id(_ mark: Mark.ID) -> CKRecord.ID { CKRecord.ID(recordName: mark.uuidString, zoneID: zone) }

    /// Nil when it cannot be read. A mark taken out can: it is a null.
    private static func content<Value: Decodable>(_ type: Value.Type, of record: CKRecord) -> Value? {
        guard let data = record.encryptedValues["data"] as? Data else { return nil }
        do { return try JSONDecoder().decode(type, from: data) } catch { return nil }
    }

    private static func tag(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        return coder.encodedData
    }

    private static func record(from tag: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: tag) else { return nil }
        coder.requiresSecureCoding = true
        return CKRecord(coder: coder)
    }
}

extension Cloud: CKSyncEngineDelegate {
    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let due = Set(pending.filter {
            guard case .saveRecord(let id) = $0 else { return true }
            return record(id) != nil
        })
        let queue = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        // Undone, or sent, since it was queued, or with a page still to come.
        syncEngine.state.remove(pendingRecordZoneChanges: queue.filter { !due.contains($0) })
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: queue.filter(due.contains)) { await self.record($0) }
    }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            memory.state = update.stateSerialization
            save()
        case .accountChange(let change):
            switch change.changeType {
            case .signIn(let user), .switchAccounts(_, let user): meet(user, syncEngine)
            case .signOut: heard(.noAccount)
            @unknown default: break
            }
        case .fetchedDatabaseChanges(let changes):
            guard let deletion = changes.deletions.first(where: { $0.zoneID == Self.zone }) else { break }
            if deletion.reason == .purged { pause(syncEngine) } else { rebuild(syncEngine) }
            save()
        case .fetchedRecordZoneChanges(let changes):
            receive(changes.modifications.map(\.record), deleted: changes.deletions.map(\.recordID))
            push()
            Task { await collect() }
        case .sentRecordZoneChanges(let changes):
            settle(changes, syncEngine)
            // The record of a conflict comes without its files.
            Task { await collect() }
        case .sentDatabaseChanges(let changes):
            isFull = changes.failedZoneSaves.contains { $0.error.code == .quotaExceeded }
            if changes.savedZones.contains(where: { $0.zoneID == Self.zone }) { syncEngine.state.add(pendingRecordZoneChanges: pending) }
            for failure in changes.failedZoneSaves { NSLog("iCloud zone not saved: %@", "\(failure.error.code)") }
        default: break
        }
    }

    private func meet(_ user: CKRecord.ID, _ engine: CKSyncEngine) {
        let isBack = memory.account == user.recordName && !memory.isPaused
        // Another account knows nothing of what the one before had.
        if memory.account != user.recordName { memory.forget() }
        memory.account = user.recordName
        heard(.available)
        memory.isUnconfirmed = isBack
        memory.isPaused = false
        if isBack {
            // Not a new zone: an empty one would hide that the copy was deleted.
            engine.state.add(pendingRecordZoneChanges: pending)
            Task { await confirm(engine) }
        } else {
            makeZone(engine)
        }
        save()
    }

    /// The marks follow once the zone is there: sent with it, they would fail and ask for it again, without end.
    private func makeZone(_ engine: CKSyncEngine) {
        engine.state.remove(pendingRecordZoneChanges: engine.state.pendingRecordZoneChanges)
        engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zone))])
    }

    /// The zone is gone, but not because the reader wanted it so.
    private func rebuild(_ engine: CKSyncEngine) {
        memory.forget()
        news += 1
        makeZone(engine)
    }

    /// The reader deleted everything from the iCloud settings: nothing queued may bring it back.
    private func pause(_ engine: CKSyncEngine) {
        memory.forget()
        memory.isPaused = true
        news += 1
        engine.state.remove(pendingDatabaseChanges: engine.state.pendingDatabaseChanges)
        engine.state.remove(pendingRecordZoneChanges: engine.state.pendingRecordZoneChanges)
    }

    private func settle(_ changes: CKSyncEngine.Event.SentRecordZoneChanges, _ engine: CKSyncEngine) {
        // Only these can go again at once: anything else would fail the same way, over and over.
        var again = Set(changes.savedRecords.map(\.recordID))
        sent(changes.savedRecords)
        isFull = changes.failedRecordSaves.contains { $0.error.code == .quotaExceeded }
        var isZoneGone = false
        for failure in changes.failedRecordSaves {
            let id = failure.record.recordID
            switch failure.error.code {
            case .serverRecordChanged:
                if let server = failure.error.serverRecord, receive([server]).isEmpty { again.insert(id) }
            case .unknownItem:
                // Deleted elsewhere while it was being changed here: the change stays.
                forget(id)
                again.insert(id)
            case .zoneNotFound: isZoneGone = true
            case .userDeletedZone: pause(engine)
            default: NSLog("iCloud record not saved: %@", "\(failure.error.code)")
            }
        }
        if isZoneGone, !memory.isPaused {
            rebuild(engine)
        } else {
            engine.state.add(pendingRecordZoneChanges: pending.filter {
                switch $0 {
                case .saveRecord(let id), .deleteRecord(let id): again.contains(id)
                @unknown default: false
                }
            })
        }
        save()
    }
}

// MARK: Two devices that changed the same thing

/// Whoever changed it since the server was last heard is right; if both did, the one in hand.
/// With nothing in common to start from, what is in iCloud came first.
private nonisolated func pick<Value: Equatable>(_ local: Value, _ base: Value?, _ server: Value) -> Value {
    guard let base else { return server }
    return local == base ? server : local
}

nonisolated extension Mark {
    /// Nil is a mark that is not there. A change outlives a deletion, and no note is lost.
    static func merging(_ local: Mark?, _ base: Mark?, _ server: Mark?) -> Mark? {
        if local == base { return server }
        if server == base { return local }
        guard let local, let server else { return local ?? server }
        func bare(_ mark: Mark) -> Mark {
            var mark = mark
            (mark.note, mark.sheets) = (nil, nil)
            return mark
        }
        var merged = pick(bare(local), base.map(bare), bare(server))
        if let base, local.note == base.note {
            merged.note = server.note
        } else if let base, server.note == base.note {
            merged.note = local.note
        } else {
            merged.note = joined(server.note, local.note)
        }
        // Names never change what they stand for: each side's own stay, and what one of them took out goes.
        let known = Set(base?.sheets ?? []), here = local.sheets ?? [], there = server.sheets ?? []
        let sheets = there.filter { here.contains($0) || !known.contains($0) } + here.filter { !there.contains($0) && !known.contains($0) }
        merged.sheets = sheets.isEmpty ? nil : sheets
        return merged
    }

    static func joined(_ first: [UUID]?, _ second: [UUID]?) -> [UUID]? {
        guard let first, let second else { return first ?? second }
        return first + second.filter { !first.contains($0) }
    }

    /// Both notes, once each.
    static func joined(_ first: String?, _ second: String?) -> String? {
        guard let first, let second else { return first ?? second }
        if first.contains(second) { return first }
        return second.contains(first) ? second : "\(first)\n\(second)"
    }
}

nonisolated extension Person {
    static func merging(_ local: Person, _ base: Person?, _ server: Person) -> Person {
        // Still at the first run: the reader is back, on a new iPhone or after deleting the app.
        guard local.isReady else { return server }
        var merged = local
        merged.name = pick(local.name, base?.name, server.name)
        merged.avatar = pick(local.avatar, base?.avatar, server.avatar)
        merged.reminders = pick(local.reminders, base?.reminders, server.reminders)
        merged.habit = Habit.merging(local.habit, base?.habit, server.habit)
        return merged
    }
}
