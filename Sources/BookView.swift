import MetalKit
import UIKit

/// The books of a version follow one another; each starts its own page count.
struct PageID: Hashable {
    var book: Int
    var page: Int
}

/// The open book: shows pages, lets a finger turn them and a pen write on them.
final class BookView: MTKView {
    private let reader: Reader
    private let marks: Marks
    private let pen: Pen
    private var version: Version
    private var textSize: Double
    private var look: Look
    private var books: [Book]
    private let renderer = FoldRenderer()
    private var metrics: PageMetrics?
    /// This book and its neighbours, per shape of the device, so folding back and forth paginates only once.
    private var layouts: [PageMetrics: [Int: BookLayout]] = [:]
    private var preparing: Task<Void, Never>?
    private var opening: Task<Void, Never>?
    private var cutting: Task<Void, Never>?
    private var textures: [PageID: MTLTexture] = [:]
    /// The visible pages in finer grain, while they are held close.
    private var sharp: [PageID: MTLTexture] = [:]
    /// The marks the textures show.
    private var shown: [Mark] = []
    /// First visible page.
    private(set) var page = PageID(book: 0, page: 0)
    /// Survives repagination, unlike the page number.
    private var anchor: Place
    /// What was being read, for when the text is cut into other pages: the middle of the open ones, or the place that was asked for.
    /// With the version it belongs to, so going back to that one leads back to the same page.
    private var focus: (place: Place, version: Version)
    private(set) var turn: PageTurn?
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0

    private var touch: UITouch?
    private var touchStart = CGPoint.zero
    private var samples: [(time: TimeInterval, point: CGPoint)] = []

    private(set) var zoom = Zoom()
    /// Where the zoom is heading on its own, and how fast.
    private var rest: (target: Zoom, time: Double)?
    private var pinch: (a: UITouch, b: UITouch, distance: CGFloat, scale: CGFloat, point: CGPoint)?
    private var pan: (touch: UITouch, from: Zoom)?
    private var stroke: Stroke?
    private let wet = CAShapeLayer()
    /// A finger that has not moved yet, and the verse it ends up holding.
    private var holding: DispatchWorkItem?
    private var held: Stop?
    private let tint = CAShapeLayer()
    private lazy var menu = UIEditMenuInteraction(delegate: self)
    private var stop: Stop?
    /// Set by who shows the panel beside the book.
    var study: Study?
    /// Opens the study on a verse, or closes it.
    var onStudy: (Stop?) -> Void = { _ in }
    /// The verse open there, softly shaded.
    private var studied: Stop?
    private var lit: Study.Lit?
    private var isCut = false
    /// The page as it was before it changed size, on its way out.
    private var veil: UIView?
    /// The closeness chosen in the settings.
    private var closeness: Double
    private let tap = UIImpactFeedbackGenerator(style: .soft)
    /// Fingers of the hand that writes: they do nothing until they lift.
    private var resting: Set<UITouch> = []
    private var lastPencil: TimeInterval = -1

    init(reader: Reader, marks: Marks, pen: Pen) {
        self.reader = reader
        self.marks = marks
        self.pen = pen
        shown = marks.all
        version = reader.version
        textSize = reader.size
        look = reader.look
        stop = reader.stop
        closeness = reader.zoom
        books = reader.version.books
        anchor = reader.place
        focus = (reader.place, reader.version)
        super.init(frame: .zero, device: renderer.device)
        renderer.prepare(self)
        isMultipleTouchEnabled = true
        layer.addSublayer(tint)
        layer.addSublayer(wet)
        addInteraction(menu)
        isAccessibilityElement = true
        accessibilityTraits = [.staticText, .causesPageTurn]
        // iOS photographs the app on its way out and shows that picture on return: never leave a sheet in mid-air.
        NotificationCenter.default.addObserver(
            self, selector: #selector(leave), name: UIApplication.willResignActiveNotification, object: nil)
        // The last frame before leaving may have found no drawable.
        NotificationCenter.default.addObserver(
            self, selector: #selector(comeBack), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    private var step: Int { metrics?.spread == true ? 2 : 1 }

    // MARK: Layout

    /// Two facing pages only when the device is open and wide.
    static func isSpread(_ size: CGSize) -> Bool { size.width > size.height && size.width >= 800 }

    /// What is left to the book beside the study, or above it. In whole points, or the screen would round it to another size.
    static func half(of size: CGSize) -> CGSize {
        size.width > size.height
            ? CGSize(width: (size.width / 2).rounded(.up), height: size.height) : CGSize(width: size.width, height: (size.height / 2).rounded(.up))
    }

    /// A side of the screen this wide is taken by the clock or the camera, and holds the buttons too.
    static func isColumn(_ side: CGFloat) -> Bool { side >= 60 }

    /// From the edge of the screen to what lies beside the column of buttons.
    static let column: CGFloat = 78

    static func metrics(_ size: CGSize, safe: UIEdgeInsets) -> PageMetrics {
        let spread = isSpread(size), side = max(safe.left, safe.right)
        // The buttons reach further in than the camera of most phones.
        let edge = isColumn(side) ? max(side, column) : side
        return PageMetrics(
            size: CGSize(width: spread ? size.width / 2 : size.width, height: size.height), spread: spread,
            top: max(safe.top, 24) + 30, bottom: max(safe.bottom, 12) + 38,
            inner: spread ? 34 : max(edge, 26), outer: max(edge, spread ? 34 : 26))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let metrics = Self.metrics(bounds.size, safe: safeAreaInsets)
        guard metrics != self.metrics else { return }
        settle()
        textures = [:]
        let asked = wasAsked
        self.metrics = metrics
        if let place = studiedPlace(in: version) {
            (anchor, focus) = (place, (place, version))
            openAnchor()
            keepPlace()
        } else {
            openAnchor()
            if !asked || anchor == firstPlace { focus = (middle, version) }
        }
        #if DEBUG
        applyDebugPose()
        #endif
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    /// Follows the reader after a choice made outside the book. Large books take a moment, so the old page stays until then.
    func follow() {
        if let study, isCut != study.isCut {
            isCut = study.isCut
            dissolve()
        }
        show(marks: visibleMarks)
        if studied != nil, study?.shown == nil, turn == nil {
            // The shade leaves slowly: what is on the screen now melts into the page without it.
            dissolve(over: 0.9)
            showStop()
        } else if stop != reader.stop || studied != study?.shown || lit != study?.lit { showStop() }
        makeRoom()
        if closeness != reader.zoom {
            closeness = reader.zoom
            if turn == nil, pinch == nil, pan == nil { rest(at: closeness) }
        }
        // Also when the choice went back to what the page shows.
        opening?.cancel()
        let jumped = reader.place != anchor
        guard let metrics, jumped || reader.version != version || reader.size != textSize || reader.look != look else { return }
        let (version, size, look, place) = (reader.version, reader.size, reader.look, reader.place)
        let restyled = version != self.version || size != textSize || look != self.look
        let books = version.books
        let index = books.firstIndex { $0.code == place.book } ?? 0
        let ready = restyled ? nil : layouts[metrics]?[index]
        opening = Task {
            let layout = if let ready { ready } else { await Self.paginate(books[index], version, size, look, metrics) }
            guard !Task.isCancelled else { return }
            settle()
            let asked = jumped || wasAsked
            if restyled {
                preparing?.cancel()
                preparing = nil
                layouts = layouts.mapValues { _ in [:] }
                textures = [:]
                (self.version, textSize, self.look, self.books) = (version, size, look, books)
            }
            layouts[metrics, default: [:]][index] = layout
            // Pages turned while a new size was being prepared still count.
            if jumped {
                anchor = place
                focus = (place, version)
                if reader.place != place { reader.place = place }
            } else {
                if let place = studiedPlace(in: version) { focus = (place, version) }
                anchor = focus(in: version)
            }
            fade {
                let left = self.page
                self.openAnchor()
                // A new size or fold moves the page numbers too, but it is still the same place.
                if jumped, self.page != left { self.marks.forgetPast() }
                guard !asked || self.anchor == self.firstPlace else { return self.keepPlace() }
                self.anchor = self.firstPlace
                self.keepPlace()
                if jumped { self.focus = (self.middle, version) }
            }
        }
    }

    /// Called while the page still has its old size: what it shows melts into the new one as the study comes or goes.
    private func dissolve(over time: TimeInterval = 0.5) {
        let old = snapshotView(afterScreenUpdates: false)
        veil?.removeFromSuperview()
        guard let old else { return }
        veil = old
        old.isUserInteractionEnabled = false
        UIView.performWithoutAnimation { addSubview(old) }
        UIView.animate(withDuration: time, delay: 0, options: .curveEaseInOut) { old.alpha = 0 } completion: { _ in old.removeFromSuperview() }
    }

    /// The study takes half of the screen, the right or the lower one. A long book takes a moment to fit in what is left.
    private func makeRoom() {
        guard let study, study.isOpen, !study.isCut, cutting == nil, bounds.width > 0 else { return }
        var safe = safeAreaInsets
        if bounds.width > bounds.height { safe.right = 0 } else { safe.bottom = 0 }
        let half = Self.metrics(Self.half(of: bounds.size), safe: safe), book = page.book, (version, textSize, look) = (version, textSize, look)
        cutting = Task {
            if layouts[half]?[book] == nil {
                let layout = await Self.paginate(books[book], version, textSize, look, half)
                if (version, textSize, look) == (self.version, self.textSize, self.look) { layouts[half, default: [:]][book] = layout }
            }
            cutting = nil
            study.cut()
        }
    }

    /// The first characters of the open pages.
    private var firstPlace: Place { place(at: layout(page.book)?.firstCharacter(of: page.page) ?? 0) }

    private var middle: Place {
        guard let layout = layout(page.book) else { return anchor }
        let start = layout.firstCharacter(of: page.page)
        let end = NSMaxRange(layout.range(of: min(page.page + step, layout.pageCount) - 1))
        // Between two verses there may be characters of neither.
        return ((start + end) / 2..<end).lazy.map(place).first { $0.verse > 0 } ?? firstPlace
    }

    private func place(at character: Int) -> Place {
        let (verse, offset) = layout(page.book)?.verse(at: character) ?? (0, 0)
        return Place(book: books[page.book].code, verse: verse, offset: offset)
    }

    private func focus(in version: Version) -> Place {
        var place = focus.place
        if version != focus.version {
            place.verse = Numbering.verse(place.verse, book: place.book, from: focus.version, to: version) ?? place.verse
        }
        return place
    }

    /// Whatever changes around it, the verse being studied stays in sight.
    private func studiedPlace(in version: Version) -> Place? {
        guard let shown = study?.shown, version.books.contains(where: { $0.code == shown.book }) else { return nil }
        return shown.verse(in: version).map { Place(book: shown.book, verse: $0) }
    }

    /// The book was opened on a verse, and no page has been turned since.
    private var wasAsked: Bool { anchor == focus(in: version) }

    private func keepPlace() { if reader.place != anchor { reader.place = anchor } }

    @concurrent nonisolated private static func paginate(
        _ book: Book, _ version: Version, _ size: Double, _ look: Look, _ metrics: PageMetrics) async -> BookLayout {
        BookLayout(text: BookText.load(book, version, size: size, look: look), title: book.singular, metrics: metrics, look: look)
    }

    func layout(_ book: Int) -> BookLayout? {
        guard let metrics else { return nil }
        if let ready = layouts[metrics]?[book] { return ready }
        let layout = BookLayout(
            text: BookText.load(books[book], version, size: textSize, look: look), title: books[book].singular, metrics: metrics, look: look)
        layouts[metrics, default: [:]][book] = layout
        return layout
    }

    /// In a spread every book starts on a left page.
    private func count(_ book: Int) -> Int {
        let pages = layout(book)?.pageCount ?? 0
        return pages + pages % step
    }

    /// The page a few leaves away, across books. Nothing past either end of the Bible.
    private func neighbour(_ distance: Int) -> PageID? {
        var id = page
        id.page += distance
        if id.page < 0 {
            guard id.book > 0 else { return nil }
            id.book -= 1
            id.page += count(id.book)
        } else if id.page >= count(id.book) {
            guard id.book + 1 < books.count else { return nil }
            id.page -= count(id.book)
            id.book += 1
        }
        return id
    }

    private func openAnchor() {
        let book = books.firstIndex { $0.code == anchor.book } ?? 0
        guard let layout = layout(book) else { return }
        let page = layout.page(containing: layout.character(of: anchor.verse, offset: anchor.offset))
        show(PageID(book: book, page: page), keepingAnchor: true)
    }

    private func show(_ target: PageID, keepingAnchor: Bool = false) {
        guard let layout = layout(target.book) else { return }
        page = PageID(book: target.book, page: target.page - target.page % step)
        zoom = Zoom(scale: closeness)
        rest = nil
        sharp = [:]
        if held != nil { menu.dismissMenu() }
        if !keepingAnchor {
            anchor = firstPlace
            focus = (middle, version)
            keepPlace()
            marks.forgetPast()
        }
        accessibilityLabel = (page.page..<page.page + step).map(layout.text(of:)).joined(separator: "\n")
        tellMarks()
        mendMarks()
        setNeedsDisplay()
        // Prepare the neighbours once this frame is out, so a swipe never waits for text drawing.
        DispatchQueue.main.async { [weak self] in self?.prepare() }
    }

    /// Away from the main thread, the neighbouring books, then this one as it is when the device is folded the other way.
    /// Meanwhile, the textures around this page.
    private func prepare() {
        guard let metrics else { return }
        let near = page.book - 1...page.book + 1
        for key in layouts.keys { layouts[key] = layouts[key]?.filter { near.contains($0.key) } }
        let missing = near.filter { books.indices.contains($0) && layouts[metrics]?[$0] == nil }
        let wanted = missing.map { (metrics, $0) }
            + layouts.filter { $0.value[page.book] == nil }.map { ($0.key, page.book) }
        if preparing == nil, let (metrics, next) = wanted.first {
            let (book, version, size, look) = (books[next], version, textSize, look)
            preparing = Task {
                let layout = await Self.paginate(book, version, size, look, metrics)
                guard !Task.isCancelled else { return }
                preparing = nil
                layouts[metrics, default: [:]][next] = layout
                prepare()
            }
        }
        let last = count(page.book)
        let around = (-step..<2 * step).filter { distance in
            let target = page.page + distance
            return !(target < 0 && missing.contains(page.book - 1) || target >= last && missing.contains(page.book + 1))
        }.compactMap(neighbour)
        textures = textures.filter { around.contains($0.key) }
        for id in around { _ = texture(id) }
        if rest == nil, pinch == nil { sharpen() }
    }

    private func fade(_ change: @escaping () -> Void) {
        UIView.transition(with: self, duration: 0.25, options: .transitionCrossDissolve) {
            change()
            self.draw()
        }
    }

    /// Without a page, blank paper.
    private func texture(_ id: PageID?) -> MTLTexture? {
        let id = id ?? PageID(book: page.book, page: -1)
        if let cached = sharp[id] ?? textures[id] { return cached }
        let texture = render(id, scale: contentScaleFactor)
        textures[id] = texture
        return texture
    }

    private func render(_ id: PageID, scale: CGFloat) -> MTLTexture? {
        guard let layout = layout(id.book) else { return nil }
        return renderer.texture(layout.metrics.size, scale: scale) {
            layout.draw(page: id.page)
            paintMarks(on: id, layout)
        }
    }

    /// The pages in sight as they lie on the book, for the first run that turns onto them.
    func visiblePages() -> [MTLTexture] { metrics == nil ? [] : (0..<step).compactMap { texture(neighbour($0)) } }

    // MARK: Marks

    /// What the eraser has touched is gone at once, though only lifting it makes it so.
    private var visibleMarks: [Mark] {
        guard let erased = stroke?.erased, !erased.isEmpty else { return marks.all }
        return marks.all.filter { !erased.contains($0.id) }
    }

    private func paintMarks(on id: PageID, _ layout: BookLayout) {
        let code = books[id.book].code, width = layout.metrics.size.width
        let here = shown.filter { $0.book == code }
        let stop = stop.flatMap { $0.book == code ? $0.verse(in: version) : nil }
        let studied = studied.flatMap { $0.book == code ? $0.verse(in: version) : nil }
        guard !here.isEmpty || stop != nil || studied != nil else { return }
        if let stop, let number = layout.number(of: stop, on: id.page) {
            MarkDrawing.paintRibbon(under: number, size: textSize, on: look.paper)
        }
        let words = layout.words(on: id.page)
        if let studied {
            look.paper.accent.withAlphaComponent(0.14).setFill()
            for line in Self.lines(of: studied, in: words) { UIBezierPath(roundedRect: line, cornerRadius: 5).fill() }
        }
        if let lit, lit.version == version, studied != nil {
            look.paper.accent.withAlphaComponent(0.34).setFill()
            for word in words where lit.spots.contains(word.spot) {
                UIBezierPath(roundedRect: word.rect.insetBy(dx: -2, dy: -2), cornerRadius: 4).fill()
            }
        }
        let margin = layout.metrics.isLeft(id.page) ? layout.metrics.outer : layout.metrics.inner
        guard let first = words.first?.spot, let last = words.last?.spot else { return }
        let own = here.filter { $0.version == version && $0.start <= last && first <= $0.end }
        let verses = words.map(\.spot.verse).reduce(into: [Int]()) { if $0.last != $1 { $0.append($1) } }
        let echoes = Mark.echoes(of: here, on: verses, in: version)
            .reduce([]) { Recognition.adding($1, to: $0, words: words) }
        // Felt tip goes under the ink.
        for felt in [true, false] {
            for mark in echoes where (mark.shape == .highlight) == felt { MarkDrawing.paint(mark, words: words, width: width, on: look.paper) }
            for mark in own where (mark.shape == .highlight) == felt { MarkDrawing.paint(mark, words: words, width: width, on: look.paper) }
        }
        // Also of those hidden under a mark made here.
        let begun = Dictionary(grouping: here.filter { $0.version != version }.compactMap { $0.echo(on: verses, in: version) }) { echo in words.firstIndex { $0.spot >= echo.start } ?? 0 }
        for (i, marks) in begun {
            let versions = Version.allCases.filter { version in marks.contains { $0.version == version } }
            MarkDrawing.paintOrigins(versions, beside: words[i], margin: margin, on: look.paper)
        }
    }

    /// What a verse covers, line by line.
    private static func lines(of verse: Int, in words: [Word]) -> [CGRect] {
        Dictionary(grouping: words.filter { $0.spot.verse == verse }, by: \.baseline).values
            .map { line in line.dropFirst().reduce(line[0].rect) { $0.union($1.rect) }.insetBy(dx: -4, dy: -3) }
            .sorted { $0.minY < $1.minY }
    }

    /// The margin beside the studied verse, while its page lies flat: where one of its lines ends there, if any does.
    private func tellSpot() {
        guard let study, study.isCut else { return }
        var spot: CGPoint?
        if turn == nil, let studied, books[page.book].code == studied.book, let verse = studied.verse(in: version),
           let words = layout(page.book)?.words(on: page.page), let margin = words.map(\.rect.maxX).max(),
           case let lines = Self.lines(of: verse, in: words), let line = lines.first(where: { $0.maxX > margin - 4 }) ?? lines.first {
            let point = CGPoint(x: (margin + 4 - zoom.origin.x) * zoom.scale, y: (line.midY - zoom.origin.y) * zoom.scale)
            if bounds.contains(point) { spot = point }
        }
        if study.spot != spot { study.spot = spot }
    }

    private func mendMarks() {
        let code = books[page.book].code
        guard marks.all.contains(where: { $0.shape == .free && $0.side == nil && $0.version == version && $0.book == code }),
              let layout = layout(page.book) else { return }
        marks.mend(to: (page.page..<page.page + step).reduce(marks.all) {
            Recognition.mended($0, words: layout.words(on: $1), version: version, book: code)
        })
    }

    /// VoiceOver reads the marks after the text of the page.
    private func tellMarks() {
        guard let layout = layout(page.book) else { return }
        // A verse carried over from the page before belongs to that one.
        let spots = (page.page..<page.page + step).flatMap(layout.words(on:)).map(\.spot)
        let begun = spots.filter { $0.word == 0 }.map(\.verse)
        let whole = layout.verse(at: layout.firstCharacter(of: page.page)).verse
        let visible = (begun.min() ?? whole)...(begun.max() ?? whole)
        if reader.visible != visible { reader.visible = visible }
        let end = NSMaxRange(layout.range(of: min(page.page + step, layout.pageCount) - 1)) - 1
        let first = layout.verse(at: layout.firstCharacter(of: page.page)).verse, last = layout.verse(at: max(end, 0)).verse
        let verses = Set(spots.map(\.verse)).sorted()
        let code = books[page.book].code, stopped = stop.flatMap { $0.book == code ? $0.verse(in: version) : nil }
        accessibilityCustomActions = verses.filter(begun.contains).map { verse in
            UIAccessibilityCustomAction(name: "\(verse == stopped ? "Togli il segno da" : "Segna qui:") \(verse.reference(to: verse))") { [weak self] _ in
                guard let self else { return false }
                reader.stop = verse == stopped ? nil : Stop(version: version, book: code, verse: verse)
                return true
            }
        }
        accessibilityCustomActions? += verses.map { verse in
            UIAccessibilityCustomAction(name: "Studia \(verse.reference(to: verse))") { [weak self] _ in
                guard let self else { return false }
                onStudy(Stop(version: version, book: code, verse: verse))
                return true
            }
        }
        let ribbon = stopped.flatMap { begun.contains($0) ? ["Sei arrivato a \($0.reference(to: $0))"] : nil } ?? []
        accessibilityValue = (ribbon + shown.filter { $0.book == books[page.book].code }.compactMap { mark in
            if mark.version == version {
                return mark.start.verse <= last && first <= mark.end.verse ? "\(mark.kind) \(mark.verses)" : nil
            }
            return mark.echo(on: verses, in: version).map { "\(mark.kind) \($0.verses) in \(mark.version.name)" }
        }).joined(separator: ", ")
    }

    /// Redraws only the pages where something changed.
    private func show(marks: [Mark]) {
        // Notes and saved pages leave nothing on the paper.
        let new = marks.filter(\.isDrawn).map { mark in
            var mark = mark
            (mark.note, mark.sheets) = (nil, nil)
            return mark
        }
        guard new != shown else { return }
        let changed = new.filter { !shown.contains($0) } + shown.filter { !new.contains($0) }
        shown = new
        tellMarks()
        for id in Set(textures.keys).union(sharp.keys) where id.page >= 0 {
            guard let layout = layouts[metrics!]?[id.book], id.page < layout.pageCount else { continue }
            let first = layout.verse(at: layout.firstCharacter(of: id.page)).verse
            let last = layout.verse(at: max(NSMaxRange(layout.range(of: id.page)) - 1, 0)).verse
            let code = books[id.book].code
            guard changed.contains(where: { mark in
                mark.book == code && (mark.version != version || mark.start.verse <= last && first <= mark.end.verse)
            }) else { continue }
            textures[id] = nil
            if sharp[id] != nil { sharp[id] = render(id, scale: contentScaleFactor * 2) }
        }
        setNeedsDisplay()
    }

    private func showStop() {
        stop = reader.stop
        studied = study?.shown
        lit = study?.lit
        tellMarks()
        textures = [:]
        for id in sharp.keys { sharp[id] = render(id, scale: contentScaleFactor * 2) }
        setNeedsDisplay()
    }

    // MARK: Holding a verse

    /// A verse is marked in two steps, so that a thumb resting on the page never does it.
    private func startHolding(_ touch: UITouch) {
        let item = DispatchWorkItem { [weak self] in self?.hold(touch) }
        holding = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: item)
    }

    private func stopHolding() {
        holding?.cancel()
        holding = nil
    }

    /// With the words of its page and where the page begins.
    private func verse(under touch: CGPoint) -> (id: PageID, words: [Word], left: CGFloat, spot: Spot)? {
        guard let metrics else { return nil }
        let point = zoom.book(touch)
        let right = metrics.spread && point.x >= metrics.size.width, left = right ? metrics.size.width : 0
        guard let id = neighbour(right ? 1 : 0), let words = layout(id.book)?.words(on: id.page) else { return nil }
        let p = CGPoint(x: point.x - left, y: point.y)
        // Between the lines the closest one counts; the margins are for the thumbs.
        let distance = { (w: Word) in hypot(max(w.rect.minX - p.x, p.x - w.rect.maxX, 0), w.rect.midY - p.y) }
        return words.filter({ $0.rect.insetBy(dx: -$0.size * 0.4, dy: -$0.size * 0.5).contains(p) })
            .min(by: { distance($0) < distance($1) }).map { (id, words, left, $0.spot) }
    }

    /// With the study open, a tap brings a verse there and lights the original of the word.
    private func pick(at point: CGPoint) {
        guard let study, study.isOpen, hypot(point.x - touchStart.x, point.y - touchStart.y) <= 6,
              let found = verse(under: touchStart) else { return }
        study.study(found.spot, of: books[found.id.book], in: version)
    }

    private func hold(_ touch: UITouch) {
        holding = nil
        guard turn == nil, touch == self.touch || touch == pan?.touch, let (id, words, left, spot) = verse(under: touchStart) else { return }
        // Until it lifts, this finger has done its part.
        resting.insert(touch)
        self.touch = nil
        pan = nil
        held = Stop(version: version, book: books[id.book].code, verse: spot.verse)
        let path = UIBezierPath()
        for r in Self.lines(of: spot.verse, in: words) {
            path.append(UIBezierPath(roundedRect: CGRect(
                x: (r.minX + left - zoom.origin.x) * zoom.scale, y: (r.minY - zoom.origin.y) * zoom.scale,
                width: r.width * zoom.scale, height: r.height * zoom.scale), cornerRadius: 5))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tint.path = path.cgPath
        tint.fillColor = look.paper.accent.withAlphaComponent(0.2).cgColor
        CATransaction.commit()
        tap.impactOccurred()
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: touchStart))
    }

    // MARK: Drawing

    override func draw(_ rect: CGRect) {
        guard let metrics else { return }
        renderer.draw(in: self, page: metrics.size, spread: metrics.spread, zoom: zoom, turn: turn) {
            texture($0.flatMap(neighbour))
        }
        tellSpot()
    }

    // MARK: Turning

    private func begin(_ direction: PageTurn.Direction, at point: CGPoint) {
        guard let metrics else { return }
        let blocked = neighbour(direction == .forward ? step : -step) == nil
        turn = PageTurn(direction: direction, single: !metrics.spread,
                        width: Float(metrics.size.width), touch: book(point), blocked: blocked)
        startLink()
    }

    private func finish(_ outcome: PageTurn.Outcome) {
        guard let direction = turn?.direction else { return }
        turn = nil
        stopLink()
        if outcome == .turned, let next = neighbour(direction == .forward ? step : -step) { show(next) } else { setNeedsDisplay() }
    }

    /// Ends a turn at once, on the page it was heading for, and lets go of the finger.
    private func settle() {
        stopHolding()
        touch = nil
        dropStroke()
        if pinch != nil || pan != nil { letGo() }
        guard let turn else { return }
        finish(turn.isCommitted ? .turned : .returned)
    }

    @objc private func leave() {
        settle()
        draw()
    }

    @objc private func comeBack() { setNeedsDisplay() }

    /// Screen point to book coordinates, with the spine at x = 0.
    private func book(_ p: CGPoint) -> SIMD2<Float> {
        let spine = metrics?.spread == true ? bounds.width / 2 : 0
        return SIMD2(Float(p.x - spine), Float(p.y))
    }

    private func startLink() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        lastTick = 0
        self.link = link
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = lastTick == 0 ? 0 : min(link.targetTimestamp - lastTick, 1.0 / 30)
        lastTick = link.targetTimestamp
        if turn != nil {
            if let outcome = turn?.step(Float(dt)) { finish(outcome) } else { draw() }
        } else if let rest {
            zoom.approach(rest.target, by: 1 - exp(-dt / rest.time))
            if zoom.isNear(rest.target) { arrive() } else { draw() }
        } else {
            stopLink()
        }
    }

    // MARK: Zoom

    private func beginPinch(_ a: UITouch, _ b: UITouch) {
        stopZoom()
        let p = a.location(in: self), q = b.location(in: self)
        pinch = (a, b, max(hypot(p.x - q.x, p.y - q.y), 1), zoom.scale,
                 zoom.book(CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)))
    }

    private func stopZoom() {
        guard rest != nil else { return }
        rest = nil
        stopLink()
    }

    /// The fingers have lifted: carries on with their speed and stops where the page can stay.
    private func letGo(velocity: CGPoint = .zero) {
        pinch = nil
        pan = nil
        let velocity = UIAccessibility.isReduceMotionEnabled ? .zero : velocity
        var target = zoom
        // Slowing down exponentially, this is how far that speed leads.
        let time = velocity == .zero ? 0.09 : 0.28
        target.origin.x -= velocity.x / zoom.scale * time
        target.origin.y -= velocity.y / zoom.scale * time
        rest = (target.rest(in: bounds.size), time)
        // Closed again by hand, it stays so on the next pages too.
        if rest?.target.isClose == false { forgetCloseness() }
        startLink()
    }

    private func forgetCloseness() {
        closeness = 1
        if reader.zoom != 1 { reader.zoom = 1 }
    }

    private func rest(at scale: Double) {
        rest = (Zoom(scale: scale, origin: zoom.origin).rest(in: bounds.size), 0.09)
        startLink()
    }

    private func arrive() {
        if let rest { zoom = rest.target }
        stopZoom()
        if zoom.scale < 1.2 { sharp = [:] }
        sharpen()
        setNeedsDisplay()
    }

    private func sharpen() {
        guard zoom.scale >= 1.2 else { return }
        // Twice as fine: beyond that the eye no longer sees the difference, the memory does.
        for id in (0..<step).compactMap(neighbour) where sharp[id] == nil {
            sharp[id] = render(id, scale: contentScaleFactor * 2)
            setNeedsDisplay()
        }
    }

    // MARK: Pen

    private func beginStroke(_ touch: UITouch) {
        guard let metrics else { return }
        settle()
        // Under the pen the page stands still.
        stopZoom()
        let p = zoom.book(touch.location(in: self))
        let right = metrics.spread && p.x >= metrics.size.width
        guard let id = neighbour(right ? 1 : 0), let layout = layout(id.book) else { return }
        stroke = Stroke(touch: touch, page: id, left: right ? metrics.size.width : 0, width: metrics.size.width,
                        words: layout.words(on: id.page), began: touch.timestamp)
        tap.prepare()
        draw([touch], ahead: [])
    }

    private func draw(_ touches: [UITouch], ahead: [UITouch]) {
        guard var stroke else { return }
        let code = books[stroke.page.book].code
        let here = pen.tool == .eraser ? marks.all.filter { $0.book == code } : []
        let verses = Set(stroke.words.map(\.spot.verse)).sorted()
        let mine = here.filter { $0.version == version } + Mark.echoes(of: here, on: verses, in: version)
        for touch in touches {
            let last = stroke.points.last
            guard stroke.add(zoom.book(touch.preciseLocation(in: self))), pen.tool == .eraser, let p = stroke.points.last else { continue }
            let from = last ?? p, steps = max(1, Int(hypot(p.x - from.x, p.y - from.y) / 6))
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps), q = CGPoint(x: from.x + (p.x - from.x) * t, y: from.y + (p.y - from.y) * t)
                // With those this stroke has already taken: what was under them is safe until the next one.
                if let mark = MarkDrawing.touched(mine, at: q, words: stroke.words, width: stroke.width, reach: Stroke.reach / zoom.scale) {
                    stroke.erased.insert(mark.id)
                    stroke.erased.formUnion(mark.twins(among: here, on: verses, in: version).map(\.id))
                }
            }
        }
        self.stroke = stroke
        show(marks: visibleMarks)
        wet.draw(stroke, ahead: ahead.map { zoom.book($0.preciseLocation(in: self)) }, tool: pen.tool, ink: pen.ink, zoom: zoom)
    }

    private func finishStroke() {
        guard let stroke else { return }
        self.stroke = nil
        wet.dry()
        if pen.tool == .eraser {
            marks.erase(stroke.erased)
        } else if let mark = Recognition.mark(
            stroke.points, tool: pen.tool, ink: pen.ink, words: stroke.words,
            version: version, book: books[stroke.page.book].code) {
            marks.change(to: Recognition.adding(mark, to: marks.all, words: stroke.words))
            if mark.shape != .free { tap.impactOccurred() }
        }
        show(marks: marks.all)
        // A page still coming to rest was stopped by the pen.
        if zoom != zoom.rest(in: bounds.size) { letGo() }
    }

    private func dropStroke() {
        guard stroke != nil else { return }
        stroke = nil
        wet.dry()
        show(marks: marks.all)
    }

    /// A turn without a finger: VoiceOver, or reduced motion.
    private func jump(_ direction: PageTurn.Direction) -> Bool {
        guard let next = neighbour(direction == .forward ? step : -step) else { return false }
        fade { self.show(next) }
        return true
    }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        let moved = switch direction {
        case .left, .next: jump(.forward)
        case .right, .previous: jump(.backward)
        default: false
        }
        if moved { UIAccessibility.post(notification: .pageScrolled, argument: "\(books[page.book].name), pagina \(page.page + 1)") }
        return moved
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Hands closing the device keep touching the screen after the app has been told to leave.
        if let state = window?.windowScene?.activationState, state != .foregroundActive { return }
        stopHolding()
        // A still picture of the page must not lie over one that moves.
        veil?.removeFromSuperview()
        let present = event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled } ?? touches
        resting.formIntersection(present)
        if let pencil = touches.first(where: { $0.type == .pencil }) {
            // The hand often lands before the tip.
            resting.formUnion(present.filter { $0 != pencil })
            pen.pencilTouched()
            beginStroke(pencil)
            return
        }
        if let stroke, stroke.isPencil || stroke.points.count > 8 && touches.first!.timestamp - stroke.began > 0.25 {
            resting.formUnion(touches)
            return
        }
        if touches.contains(where: { $0.timestamp - lastPencil < 0.3 }) && lastPencil >= 0 {
            resting.formUnion(touches)
            return
        }
        if let stroke, stroke.points.count <= 8, touches.first!.timestamp - stroke.began > 0.5 {
            // Still for that long, it was a thumb holding the book.
            resting.insert(stroke.touch)
            dropStroke()
        }
        let down = present.subtracting(resting)
        guard down.count == 1, let first = touches.first else {
            // Two fingers are a pinch, not a swipe: let go of the sheet until all of them have lifted.
            if touch != nil { turn?.release(velocity: .zero) }
            touch = nil
            pan = nil
            dropStroke()
            if turn == nil, pinch == nil, down.count == 2 { let two = Array(down); beginPinch(two[0], two[1]) }
            return
        }
        if pen.isOn, !pen.pencilOnly { return beginStroke(first) }
        if zoom.isClose {
            stopZoom()
            pan = (first, zoom)
            touchStart = first.location(in: self)
            samples = [(first.timestamp, touchStart)]
            startHolding(first)
            return
        }
        if rest != nil { arrive() }
        touch = first
        touchStart = first.location(in: self)
        samples = [(first.timestamp, touchStart)]
        guard let turn else { return startHolding(first) }
        if turn.isLanding { finish(.turned) } else { self.turn?.regrab(at: book(touchStart)) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let stroke {
            guard touches.contains(stroke.touch) else { return }
            return draw(event?.coalescedTouches(for: stroke.touch) ?? [stroke.touch], ahead: event?.predictedTouches(for: stroke.touch) ?? [])
        }
        if let pinch {
            guard touches.contains(pinch.a) || touches.contains(pinch.b) else { return }
            let p = pinch.a.location(in: self), q = pinch.b.location(in: self)
            zoom.hold(pinch.point, under: CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2),
                      scale: pinch.scale * hypot(p.x - q.x, p.y - q.y) / pinch.distance, in: bounds.size)
            return setNeedsDisplay()
        }
        if let pan {
            guard touches.contains(pan.touch) else { return }
            let point = pan.touch.location(in: self)
            sample(pan.touch, point)
            if hypot(point.x - touchStart.x, point.y - touchStart.y) > 6 { stopHolding() }
            zoom.hold(pan.from.book(touchStart), under: point, scale: pan.from.scale, in: bounds.size)
            return setNeedsDisplay()
        }
        guard let touch, touches.contains(touch) else { return }
        let point = touch.location(in: self)
        sample(touch, point)
        if turn != nil {
            turn?.drag(to: book(point))
            // Pushed all the way down, the sheet lets go, so the same swipe can lift the next one.
            if let outcome = turn?.landed {
                finish(outcome)
                touchStart = point
                samples = [(touch.timestamp, point)]
            }
            return
        }
        let dx = point.x - touchStart.x
        if hypot(dx, point.y - touchStart.y) > 6 { stopHolding() }
        guard abs(dx) > 6, !UIAccessibility.isReduceMotionEnabled else { return }
        begin(dx < 0 ? .forward : .backward, at: point)
    }

    private func sample(_ touch: UITouch, _ point: CGPoint) {
        samples.append((touch.timestamp, point))
        samples.removeAll { touch.timestamp - $0.time > 0.08 }
    }

    private func velocity(_ touch: UITouch, _ point: CGPoint) -> CGPoint {
        guard let first = samples.first, touch.timestamp - first.time > 0.004 else { return .zero }
        let dt = touch.timestamp - first.time
        return CGPoint(x: (point.x - first.point.x) / dt, y: (point.y - first.point.y) / dt)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches, cancelled: false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches, cancelled: true) }

    private func end(_ touches: Set<UITouch>, cancelled: Bool) {
        stopHolding()
        resting.subtract(touches)
        if let stroke, touches.contains(stroke.touch) {
            if stroke.isPencil { lastPencil = stroke.touch.timestamp }
            if cancelled { dropStroke() } else { finishStroke() }
            return
        }
        if let pinch, touches.contains(pinch.a) || touches.contains(pinch.b) { return letGo() }
        if let pan, touches.contains(pan.touch) { return endPan(pan.touch, from: pan.from, cancelled: cancelled) }
        guard let touch, touches.contains(touch) else { return }
        self.touch = nil
        let point = touch.location(in: self)
        if turn != nil {
            let speed = cancelled ? .zero : velocity(touch, point)
            turn?.release(velocity: SIMD2(Float(speed.x), Float(speed.y)))
        } else if !cancelled, UIAccessibility.isReduceMotionEnabled, abs(point.x - touchStart.x) > 40 {
            _ = jump(point.x < touchStart.x ? .forward : .backward)
        } else if !cancelled {
            pick(at: point)
        }
    }

    /// Dragged on from the edge of a page held close, the next one comes.
    private func endPan(_ touch: UITouch, from: Zoom, cancelled: Bool) {
        if !cancelled, touch.tapCount == 2 {
            pan = nil
            forgetCloseness()
            return rest(at: 1)
        }
        let point = touch.location(in: self), dx = point.x - touchStart.x
        let atStart = from.origin.x < 1, atEnd = from.origin.x > bounds.width - bounds.width / from.scale - 1
        if !cancelled, abs(dx) > 60, abs(dx) > abs(point.y - touchStart.y), dx < 0 ? atEnd : atStart {
            pan = nil
            if jump(dx < 0 ? .forward : .backward) { return }
        }
        if !cancelled { pick(at: point) }
        letGo(velocity: cancelled ? .zero : velocity(touch, point))
    }

    #if DEBUG
    /// Freezes a turn for screenshots: -pose "forward,startX,startY,x,y" in screen points; -page N.
    private func applyDebugPose() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "page") != nil, let layout = layout(page.book) {
            show(PageID(book: page.book, page: min(max(0, defaults.integer(forKey: "page")), layout.pageCount - 1)))
        }
        guard let parts = defaults.string(forKey: "pose")?.split(separator: ","), parts.count == 5 else { return }
        let v = parts.dropFirst().compactMap { Double($0) }
        begin(parts[0] == "forward" ? .forward : .backward, at: CGPoint(x: v[0], y: v[1]))
        turn?.drag(to: book(CGPoint(x: v[2], y: v[3])))
    }
    #endif
}

extension BookView: UIEditMenuInteractionDelegate {
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                             suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let held else { return nil }
        let here = stop?.book == held.book && stop?.verse(in: held.version) == held.verse
        let open = study.flatMap { $0.isOpen ? $0.verse : nil }
        let isStudied = open?.book == held.book && open?.verse(in: held.version) == held.verse
        return UIMenu(children: [
            UIAction(
                title: here ? "Togli il segno" : "Segna qui", image: UIImage(systemName: here ? "bookmark.slash" : "bookmark")
            ) { [reader] _ in reader.stop = here ? nil : held },
            UIAction(
                title: isStudied ? "Chiudi lo studio" : "Studia", image: UIImage(systemName: isStudied ? "xmark" : "text.magnifyingglass")
            ) { [weak self] _ in self?.onStudy(isStudied ? nil : held) }
        ])
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        tint.path?.boundingBox ?? .null
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, willDismissMenuFor configuration: UIEditMenuConfiguration,
                             animator: UIEditMenuInteractionAnimating) {
        held = nil
        tint.path = nil
    }
}
