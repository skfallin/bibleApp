import Foundation
import Testing
@testable import Bibbia

@MainActor struct ProfileTests {
    private func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func staysAfterClosing() throws {
        let file = try folder().appending(path: "Profile.json")
        let profile = Profile(file: file)
        profile.person.name = "Anna"
        profile.person.habit.add(600, on: 20_000)
        #expect(Profile(file: file).person == profile.person)
    }

    @Test func unreadableProfileIsSetAside() throws {
        let folder = try folder(), file = folder.appending(path: "Profile.json")
        try Data("no".utf8).write(to: file)
        let profile = Profile(file: file)
        profile.person.name = "Anna"
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }

    @Test func saysWhen() {
        #expect(Goal(every: 7, hour: 1).atTime == "all’01:00")
        // 1 January 1970 was a Thursday.
        #expect(Day.name(0, from: 0) == "oggi")
        #expect(Day.name(1, from: 0) == "domani")
        #expect(Day.name(5, from: 0) == "martedì 6")
    }
}
