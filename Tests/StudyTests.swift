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
