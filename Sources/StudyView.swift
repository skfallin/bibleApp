import SwiftUI

/// The half of the screen beside or under the page: a verse word by word, then the word picked in it.
struct StudyView: View {
    /// A panel this low shows one thing at a time.
    private static let low: CGFloat = 500

    let reader: Reader
    let study: Study
    let margins: EdgeInsets
    let close: () -> Void
    @State private var verseHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let isLow = geometry.size.height < Self.low
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.top, margins.top)
                    .padding(.leading, margins.leading)
                    .padding(.trailing, margins.trailing - 12)
                if !(isLow && study.word != nil) {
                    verse
                        .frame(maxHeight: study.word == nil ? .infinity : min(verseHeight, geometry.size.height * 0.42))
                        .transition(.opacity)
                }
                if let word = study.word, let text = study.text, let lexicon = study.lexicon, study.words.indices.contains(word) {
                    WordCard(reader: reader, study: study, text: text, lexicon: lexicon, form: study.words[word], margins: margins) { pick(nil) }
                        .id(text.lemma[study.words[word]])
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .clipped()
        }
        .background(Color(Look.now.paper.page))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .task(id: study.verse.book) { await study.load() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, close)
    }

    private var header: some View {
        HStack(spacing: 0) {
            title
                .font(.custom("IowanOldStyle-Roman", size: 21, relativeTo: .title3))
                .foregroundStyle(Color(BookText.ink))
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { study.title = $0 }
            Spacer(minLength: 8)
            StepButton("chevron.left", "Versetto precedente") { study.step(-1, reader: reader) }.disabled(!study.canStep(-1))
            StepButton("chevron.right", "Versetto successivo") { study.step(1, reader: reader) }.disabled(!study.canStep(1))
            // A word and not a cross, which closes the card of a word.
            Button(action: close) {
                Text("Fine")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color(BookText.accent))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Chiudi lo studio")
        }
        .frame(minHeight: 44)
    }

    private var title: Text {
        let here = study.verse.verse(in: reader.version) ?? study.verse.verse
        let name = reader.version.books.first { $0.code == study.verse.book }?.singular ?? ""
        return Text("\(name) \(Text("\(here / 1000):\(here % 1000)").foregroundStyle(Color(BookText.accent)))")
    }

    @ViewBuilder private var verse: some View {
        if !Study.hasText(study.verse.book) {
            message("Per questo libro non ci sono le parole originali. Ci sono per l’Antico Testamento ebraico e per il Nuovo.")
        } else if let text = study.text, study.isLoaded {
            // Read here with their text: on its way out this view would look up the words of the next book in it.
            let words = study.words
            if words.isEmpty {
                message("Questo versetto manca nel testo greco usato qui: i manoscritti più antichi non lo hanno.")
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Flow(spacing: 4, line: 10) {
                                ForEach(Array(words.enumerated()), id: \.offset) { i, form in
                                    // Or VoiceOver would read the Hebrew from the left, the last word first.
                                    cell(i, form, text).accessibilitySortPriority(Double(words.count - i))
                                }
                            }
                            .accessibilityElement(children: .contain)
                            .environment(\.layoutDirection, StudyText.isGreek(text.code) ? .leftToRight : .rightToLeft)
                            // The cells have room around the words for the box of the one picked.
                            .padding(.horizontal, -8)
                            if study.word == nil {
                                Text(study.missed.map { "Per «\($0)» non c’è una parola \(StudyText.isGreek(text.code) ? "greca" : "ebraica") sicura." }
                                    ?? "Tocca una parola per vedere cosa significa e dove ritorna. Toccala nella Bibbia per trovarla qui.")
                                    .id("hint")
                                    .font(.footnote)
                                    .foregroundStyle(Color(BookText.ink).opacity(0.7))
                            }
                        }
                        .padding(.leading, margins.leading)
                        .padding(.trailing, margins.trailing)
                        .padding(.top, 6)
                        .padding(.bottom, study.word == nil ? margins.bottom : 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { verseHeight = $0 }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: study.word ?? study.found, initial: true) { _, word in if let word { withAnimation(motion) { scroll.scrollTo(word) } } }
                    .onChange(of: study.missed, initial: true) { if study.missed != nil { withAnimation(motion) { scroll.scrollTo("hint") } } }
                }
                .id("\(study.verse.book) \(study.verse.verse)")
            }
        } else {
            Color.clear
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.custom("IowanOldStyle-Roman", size: 17, relativeTo: .body))
            .foregroundStyle(Color(BookText.ink).opacity(0.8))
            .padding(.leading, margins.leading)
            .padding(.trailing, margins.trailing)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func cell(_ i: Int, _ form: Int, _ text: StudyText) -> some View {
        let isPicked = study.word == i || study.found == i, ink = Color(BookText.ink)
        return Button { pick(study.word == i ? nil : i) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(text.text[form]).font(Self.original(20, greek: StudyText.isGreek(text.code), .title3)).uncut(StudyText.isGreek(text.code))
                Group {
                    Text(text.translit[form])
                        .font(.custom("IowanOldStyle-Italic", size: 13, relativeTo: .footnote))
                        .foregroundStyle(ink.opacity(0.7))
                    Text(text.gloss[form]).font(.custom("IowanOldStyle-Roman", size: 15, relativeTo: .subheadline))
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .foregroundStyle(ink)
            // With the room around it, wide enough for a finger.
            .frame(minWidth: 28, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(BookText.accent).opacity(isPicked ? 0.1 : 0), in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color(BookText.accent), lineWidth: 1.5).opacity(isPicked ? 1 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(PressedRow())
        .accessibilityLabel("\(text.gloss[form]), \(text.translit[form])")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private var motion: Animation { reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0) }

    private func pick(_ word: Int?) { withAnimation(motion) { study.pick(word) } }

    /// The book's typeface has Greek but not Hebrew.
    static func original(_ size: CGFloat, greek: Bool, _ style: Font.TextStyle) -> Font {
        greek ? .custom("IowanOldStyle-Roman", size: size, relativeTo: style) : .custom("TimesNewRomanPSMT", size: size * 1.15, relativeTo: style)
    }
}

private struct StepButton: View {
    let icon: String, name: String, action: () -> Void

    init(_ icon: String, _ name: String, action: @escaping () -> Void) { (self.icon, self.name, self.action) = (icon, name, action) }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(StepStyle())
        .accessibilityLabel(name)
    }
}

private struct StepStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(BookText.accent))
            .opacity(!isEnabled ? 0.3 : configuration.isPressed ? 0.5 : 1)
    }
}

/// What a word means, how often it is found and where.
private struct WordCard: View {
    let reader: Reader
    let study: Study
    let text: StudyText
    let lexicon: Lexicon
    let form: Int
    let margins: EdgeInsets
    let close: () -> Void
    @State private var uses: [Use] = []
    @AccessibilityFocusState private var isRead: Bool

    private var lemma: Int { text.lemma[form] }

    var body: some View {
        let ink = Color(BookText.ink), shape = UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous)
        let here = text.notes[text.note[form]], counts = lexicon.counts(lemma), total = counts.reduce(0) { $0 + $1.count }
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(lexicon.lemma[lemma]).font(StudyView.original(27, greek: lexicon.isGreek, .title)).uncut(lexicon.isGreek)
                    .accessibilityLabel(lexicon.translit[lemma])
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isRead)
                Spacer(minLength: 0)
                StepButton("xmark", "Chiudi la parola", action: close)
            }
            .foregroundStyle(ink)
            .padding(.top, 10)
            .padding(.leading, margins.leading)
            .padding(.trailing, margins.trailing - 12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text("\(Text(lexicon.translit[lemma]).font(.custom("IowanOldStyle-Italic", size: 15, relativeTo: .subheadline))) · \(lexicon.kind[lemma]) · Strong \(lexicon.strong[lemma])")
                        .font(.custom("IowanOldStyle-Roman", size: 15, relativeTo: .subheadline))
                        .foregroundStyle(ink.opacity(0.7))
                    Text(lexicon.senses[lemma].joined(separator: "; "))
                        .font(.custom("IowanOldStyle-Roman", size: 18, relativeTo: .body))
                        .padding(.top, 10)
                    if !here.isEmpty {
                        Text("Qui: \(here)")
                            .font(.custom("IowanOldStyle-Roman", size: 15, relativeTo: .subheadline))
                            .foregroundStyle(ink.opacity(0.8))
                            .padding(.top, 4)
                    }
                    Text(total == 1 ? "Una volta sola \(testament)" : "\(total) volte \(testament)")
                        .font(.custom("IowanOldStyle-Roman", size: 15, relativeTo: .subheadline))
                        .padding(.top, 18)
                    strip(counts).padding(.top, 8).padding(.bottom, 10)
                    ForEach(uses) { use in
                        Button { withAnimation(.easeOut(duration: 0.2)) { study.open(use, lemma: lemma, reader: reader) } } label: { row(use) }
                            .buttonStyle(PressedRow())
                            .accessibilityHint("Apre il versetto")
                    }
                    if total > lexicon.verses[lemma].count, lexicon.verses[lemma].count > 1, total > 300 {
                        Text("È una parola molto frequente: qui c’è una scelta di versetti da ogni libro.")
                            .font(.footnote).foregroundStyle(ink.opacity(0.7)).padding(.top, 14)
                    }
                    Text("Testo e grammatica: \(lexicon.isGreek ? "MACULA Greek, © Biblica" : "STEPBible.org, Tyndale House"), CC BY 4.0. Significati in italiano scritti con l’aiuto dell’intelligenza artificiale: possono contenere errori.")
                        .font(.caption)
                        .foregroundStyle(ink.opacity(0.7))
                        .padding(.top, 18)
                }
                .foregroundStyle(ink)
                .padding(.leading, margins.leading)
                .padding(.trailing, margins.trailing)
                .padding(.bottom, margins.bottom)
            }
        }
        .background(card, in: shape)
        .clipShape(shape)
        .overlay { shape.strokeBorder(ink.opacity(0.12)).padding([.horizontal, .bottom], -1) }
        .clipped()
        .task(id: reader.version) { uses = await Use.all(lexicon.verses[lemma], in: reader.version) }
        .onAppear { isRead = true }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, close)
    }

    private var testament: String { lexicon.isGreek ? "nel Nuovo Testamento" : "nell’Antico Testamento" }

    /// A bar for each book of the Testament.
    private func strip(_ counts: [(book: Book, count: Int)]) -> some View {
        let most = max(counts.map(\.count).max() ?? 1, 1), found = counts.filter { $0.count > 0 }.sorted { $0.count > $1.count }
        let here = counts.first { $0.book.code == study.verse.book }.map { "\($0.book.name) \($0.count)" } ?? ""
        return VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(counts, id: \.book) { book, count in
                    Capsule()
                        .fill(book.code == study.verse.book ? Color(BookText.accent) : Color(BookText.ink).opacity(count == 0 ? 0.15 : 0.55))
                        .frame(height: count == 0 ? 2 : 4 + 32 * CGFloat(count) / CGFloat(most))
                }
            }
            .frame(height: 36, alignment: .bottom)
            HStack {
                Text(counts.first?.book.name ?? "")
                Spacer()
                // What the bar in this color counts.
                Text(here).foregroundStyle(Color(BookText.accent))
                Spacer()
                Text(counts.last?.book.name ?? "")
            }
            .font(.caption)
            .foregroundStyle(Color(BookText.ink).opacity(0.7))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dove si trova di più: " + found.prefix(3).map { "\($0.book.name) \($0.count)" }.joined(separator: ", ") + ". Qui: \(here)")
    }

    private func row(_ use: Use) -> some View {
        let isHere = use.book == study.verse.book && use.verse == study.verse.verse
        return VStack(alignment: .leading, spacing: 2) {
            Text(isHere ? "\(use.name), questo versetto" : use.name)
                .font(.custom("IowanOldStyle-Roman", size: 15, relativeTo: .subheadline))
                .foregroundStyle(Color(BookText.accent))
            Text(use.text).font(.custom("IowanOldStyle-Roman", size: 16, relativeTo: .callout)).multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(Color(BookText.ink).opacity(0.12)).frame(height: 0.5) }
        .contentShape(.rect)
    }
}

/// The accents of a Greek capital stand before it, outside the space of the text, where they would be cut.
nonisolated private struct Uncut: TextRenderer {
    var displayPadding: EdgeInsets { EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}

private extension Text {
    /// Hebrew needs no room, and right to left the padding would move it.
    @ViewBuilder func uncut(_ greek: Bool) -> some View {
        if greek { textRenderer(Uncut()) } else { self }
    }
}

/// Words one after the other, on as many lines as they need. Right to left it is mirrored by SwiftUI.
private struct Flow: Layout {
    let spacing: CGFloat
    let line: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity, frames = frames(subviews, in: width)
        return CGSize(width: width.isFinite ? width : frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(subviews, in: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(_ subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        return subviews.map { view in
            // Very large type wraps inside its own cell.
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { (x, y, height) = (0, y + height + line, 0) }
            defer { x += size.width + spacing; height = max(height, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
