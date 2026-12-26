import Foundation
import Testing
import UIKit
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

    @Test func readsAProfileFromBeforeChaptersWereCounted() throws {
        let file = try folder().appending(path: "Profile.json")
        try Data("""
        {"name":"Anna","avatar":"tabby-cat","reminders":true,"isReady":true,"habit":{"seconds":{"20000":600},\
        "changes":[{"day":20000,"goal":{"every":2,"minutes":10,"hour":21,"minute":0}}]}}
        """.utf8).write(to: file)
        let person = Profile(file: file).person
        #expect(person.name == "Anna")
        #expect(person.habit.streak(on: 20_000) == 1)
        #expect(person.habit.goal.amount == "10 minuti")
    }

    @Test func everySealOpensItsPassageInEveryVersion() throws {
        for version in Version.allCases {
            for seal in Seal.all {
                let book = try #require(version.books.first { $0.code == seal.place.book })
                let chapter = seal.place.verse / 1000, verse = seal.place.verse % 1000
                #expect(!BookText.verses(book, version)[chapter - 1][verse - 1].isEmpty)
                #expect(seal.passage == "\(book.name) \(chapter):\(verse)")
                #expect(UIImage(systemName: seal.symbol) != nil)
            }
        }
    }

    @Test func unreadableProfileIsSetAside() throws {
        let folder = try folder(), file = folder.appending(path: "Profile.json")
        try Data("no".utf8).write(to: file)
        let profile = Profile(file: file)
        profile.person.name = "Anna"
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }

    @Test func aProfileThatCannotBeReadYetIsNotWrittenOver() throws {
        let file = try folder().appending(path: "Profile.json")
        Profile(file: file).person.name = "Anna"
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        let profile = Profile(file: file)
        profile.person.name = "Bruno"
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        #expect(Profile(file: file).person.name == "Anna")
        #expect(!profile.isLoaded)
        profile.retry()
        #expect(profile.isLoaded)
        #expect(profile.person.name == "Anna")
        profile.person.name = "Carla"
        #expect(Profile(file: file).person.name == "Carla")
    }

    @Test func aProfileThatCannotBeSetAsideIsNotWrittenOver() throws {
        let folder = try folder(), file = folder.appending(path: "Profile.json")
        try Data("no".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        let profile = Profile(file: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        profile.person.name = "Anna"
        #expect(try Data(contentsOf: file) == Data("no".utf8))
        profile.retry()
        #expect(Profile(file: file).person.name == "Anna")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }

    @Test(arguments: [
        "", #"{"day":100,"goal":{"every":0,"minutes":10,"hour":21,"minute":0}}"#,
        #"{"day":100,"goal":{"every":1,"minutes":9223372036854775807,"hour":21,"minute":0}}"#,
        #"{"day":-9223372036854775808,"goal":{"every":1,"minutes":10,"hour":21,"minute":0}}"#,
        #"{"day":100,"goal":{"every":1,"minutes":10,"hour":21,"minute":0}},{"day":90,"goal":{"every":1,"minutes":10,"hour":21,"minute":0}}"#,
    ]) func aHabitThatMakesNoSenseIsSetAside(changes: String) throws {
        let folder = try folder(), file = folder.appending(path: "Profile.json")
        try Data(#"{"name":"Anna","avatar":"tabby-cat","reminders":true,"isReady":true,"habit":{"seconds":{},"changes":[\#(changes)]}}"#.utf8).write(to: file)
        let person = Profile(file: file).person
        #expect(person.name.isEmpty && person.habit.streak(on: Day.of(.now)) == 0)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func saysWhen() {
        #expect(Goal(every: 7, hour: 1).atTime == "all’01:00")
        // 1 January 1970 was a Thursday.
        #expect(Day.name(0, from: 0) == "oggi")
        #expect(Day.name(1, from: 0) == "domani")
        #expect(Day.name(5, from: 0) == "martedì 6")
    }
}
