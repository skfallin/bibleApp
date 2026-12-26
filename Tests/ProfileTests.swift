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

    @Test func saysWhen() {
        #expect(Goal(every: 7, hour: 1).atTime == "all’01:00")
        // 1 January 1970 was a Thursday.
        #expect(Day.name(0, from: 0) == "oggi")
        #expect(Day.name(1, from: 0) == "domani")
        #expect(Day.name(5, from: 0) == "martedì 6")
    }
}
