import Foundation
import Testing
@testable import Bibbia

struct StudyTests {
    @Test func everyFormLeadsToAWord() async {
        for code in Lexicon.books {
            let text = await StudyText.load(code)
            #expect(text.verses.count == (Book.old + Book.new).first { $0.code == code }?.chapters, "\(code)")
            let forms = text.verses.joined().joined()
            #expect(forms.allSatisfy(text.text.indices.contains), "\(code)")
            #expect([text.translit.count, text.lemma.count, text.note.count, text.gloss.count].allSatisfy { $0 == text.text.count }, "\(code)")
            #expect(text.note.allSatisfy(text.notes.indices.contains), "\(code)")
        }
    }

    @Test func aWordKnowsWhereItReturns() async throws {
        let john = await StudyText.load("JOH"), greek = await Lexicon.load(greek: true)
        let form = try #require(john.words(of: 1005).first { greek.strong[john.lemma[$0]] == "G2638" })
        let word = john.lemma[form]
        #expect(greek.lemma[word].hasPrefix("καταλαμβάν"))
        #expect(greek.counts(word).count == 27)
        #expect(greek.counts(word).reduce(0) { $0 + $1.count } == 15)
        let uses = await Use.all(greek.verses[word], in: .riveduta)
        #expect(uses.contains { $0.name == "Giovanni 1:5" && $0.text.contains("tenebre") })
        let hebrew = await Lexicon.load(greek: false), genesis = await StudyText.load("GEN")
        #expect(hebrew.strong[genesis.lemma[genesis.words(of: 1001)[0]]] == "H7225")
        #expect(hebrew.counts(0).count == 39)
    }

    @Test func versesFollowEachOtherAcrossChapters() async {
        let john = await StudyText.load("JOH")
        #expect(john.verse(-1, from: 1001) == nil)
        #expect(john.verse(1, from: 1051) == 2001)
        #expect(john.verse(-1, from: 2001) == 1051)
        #expect(john.verse(1, from: 21025) == nil)
        #expect(john.words(of: 99001).isEmpty)
    }

    @MainActor @Test func theStudyGoesWithThePages() async {
        let reader = Reader(defaults: UserDefaults(suiteName: "study-\(UUID())")!), study = Study()
        reader.place = Place(book: "JOH", verse: 1001)
        reader.visible = 1001...1010
        study.open(Stop(version: .riveduta, book: "JOH", verse: 1005))
        await study.load()
        study.pick(2)
        study.follow(reader)
        #expect(study.verse.verse == 1005 && study.word == 2)
        // The page turned: it begins with the end of verse 10.
        reader.place = Place(book: "JOH", verse: 1010, offset: 20)
        reader.visible = 1011...1018
        study.follow(reader)
        #expect(study.verse.verse == 1011 && study.word == nil)
        study.step(-1, reader: reader)
        #expect(study.verse.verse == 1010 && reader.place == Place(book: "JOH", verse: 1010))
        // The added books have no original here.
        #expect(!Study.hasText("TOB"))
        // The page gives up its half only while the study is open.
        study.cut()
        #expect(study.isCut)
        study.close()
        study.cut()
        #expect(!study.isCut)
    }

    @MainActor @Test func theVerseStaysShadedForAWhileAfterTheStudy() async throws {
        let reader = Reader(defaults: UserDefaults(suiteName: "study-\(UUID())")!), study = Study()
        let stop = Stop(version: .riveduta, book: "JOH", verse: 1005)
        reader.place = Place(book: "JOH", verse: 1001)
        reader.visible = 1001...1010
        study.open(stop)
        study.close(lingering: .milliseconds(50))
        #expect(!study.isOpen && study.shown == stop)
        try await Task.sleep(for: .milliseconds(400))
        #expect(study.shown == nil)
        // Turning the page is reading on.
        study.open(stop)
        study.close()
        study.follow(reader)
        #expect(study.shown == stop)
        reader.place = Place(book: "JOH", verse: 1011)
        reader.visible = 1011...1018
        study.follow(reader)
        #expect(study.shown == nil && study.verse == stop)
    }

    @Test func theVersionsStandSideBySide() async throws {
        let list = await Reading.all(of: Stop(version: .riveduta, book: "JON", verse: 2001), in: [.riveduta, .diodati], reading: .diodati)
        #expect(list.map(\.version) == [.diodati, .riveduta] && list.map(\.number) == [2002, 2001])
        #expect(list[0].words.filter(\.isNew).isEmpty)
        let same = await Reading.all(of: Stop(version: .riveduta, book: "JOH", verse: 1001), in: [.riveduta, .diodati], reading: .riveduta)
        let new = same[1].words.filter(\.isNew).map(\.text).joined(separator: " ")
        #expect(!new.contains("Dio") && !new.contains("principio"))
    }

    @Test func aVerseHasOthersLikeIt() async throws {
        let list = await Passages.about(Stop(version: .riveduta, book: "JOH", verse: 3016), in: .riveduta)
        #expect(list.first?.name == "Romani 5:8" && list.contains { $0.name.hasPrefix("1 Giovanni 4:9-10") })
        #expect(await Passages.about(Stop(version: .riveduta, book: "TOB", verse: 1001), in: .riveduta).isEmpty)
        // Every book has its file, as long as the book itself.
        for book in Version.riveduta.books {
            let found: [[[Int]]] = StudyText.read("\(book.code)-altrove")
            let chapters = BookText.verses(book, .riveduta).map(\.count)
            #expect(found.map(\.count) == chapters)
        }
    }

    @MainActor @Test func theStudyLeavesTheBookWhereItWas() throws {
        let reader = Reader(defaults: try #require(UserDefaults(suiteName: UUID().uuidString))), study = Study()
        let start = Place(book: "JOH", verse: 3010)
        reader.place = start
        reader.visible = 3010...3020
        study.open(Stop(version: reader.version, book: "JOH", verse: 3016))
        study.open(Use(id: 0, book: "ROM", verse: 5008, name: "", text: ""), reader: reader)
        #expect(reader.place.book == "ROM" && study.origin?.verse.verse == 3016)
        study.finish(reader)
        #expect(reader.place == start && study.shown == nil && study.lit == nil)
    }

    @MainActor @Test func aWordOnThePageLightsItsOriginal() async throws {
        let study = Study(), john = try #require(Version.riveduta.books.first { $0.code == "JOH" })
        let genesis = try #require(Version.riveduta.books.first { $0.code == "GEN" })
        func tap(_ word: String, _ verse: Int, _ book: Book, _ version: Version = .riveduta) async throws -> String? {
            let words = BookText.tokens(of: verse, in: BookText.verses(book, version), version)
            study.study(Spot(verse: verse, word: try #require(words.firstIndex { $0.contains(word) })), of: book, in: version)
            await study.load()
            return study.found.flatMap { study.lexicon?.lemma[study.text!.lemma[study.words[$0]]] }
        }
        study.open(Stop(version: .riveduta, book: "JOH", verse: 1001))
        // The first tap comes before the book is read.
        #expect(try await tap("dottore", 3002, john) == "διδάσκαλος")
        #expect(study.verse.verse == 3002 && study.word == nil)
        #expect(try await tap("Maestro", 3002, john) == "ῥαββί")
        #expect(try await tap("notte", 3002, john) == "νύξ")
        #expect(study.tab == .words && study.lit?.spots.count == 1)
        // In Greek there is no verb here.
        #expect(try await tap("sei", 3002, john) == nil)
        #expect(study.missed == "sei" && study.lit?.spots.count == 1)
        #expect(try await tap("sei", 3002, john, .nta) == nil)
        study.pick(1)
        #expect(study.found == nil && study.missed == nil)
        #expect(try await tap("cieli", 1001, genesis) == "שָׁמַיִם")
        for greek in [true, false] {
            let lexicon = await Lexicon.load(greek: greek)
            #expect(lexicon.links.links.count == lexicon.lemma.count)
        }
    }

    @MainActor @Test func anotherVerseOpensOnTheSameWord() async throws {
        let reader = Reader(defaults: UserDefaults(suiteName: "study-\(UUID())")!), study = Study()
        study.open(Stop(version: .riveduta, book: "JOH", verse: 1001))
        await study.load()
        let greek = try #require(study.lexicon), word = try #require(greek.strong.firstIndex(of: "G2638"))
        let use = try #require(await Use.all(greek.verses[word], in: .riveduta).first { $0.book != "JOH" })
        study.open(use, lemma: word, reader: reader)
        #expect(reader.place.book == use.book && study.words.isEmpty)
        await study.load()
        let picked = try #require(study.word)
        #expect(study.text?.lemma[study.words[picked]] == word)
    }
}
