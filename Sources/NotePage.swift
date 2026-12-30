import PaperKit
import PencilKit
import SwiftUI

/// The page where one takes notes on a passage. The passage is not part of it: a Bible may not be copied to iCloud,
/// so what is kept is measured from the foot of the verses, which are drawn anew each time.
@Observable final class NoteSheet: PaperMarkupViewController.Delegate {
    /// As wide on every screen, larger or smaller: what was written beside a word stays beside it.
    static let width: CGFloat = 560
    static let margin: CGFloat = 36

    let entry: Entry
    let controller: PaperMarkupViewController
    /// Where the verses end and the blank page begins.
    let head: CGFloat
    private(set) var canUndo = false
    private(set) var canRedo = false
    private(set) var hasFailed = false
    /// With the tools away the finger scrolls the page and moves what is on it.
    var isDrawing = true {
        didSet {
            controller.pencilKitResponderState.toolPickerVisibility = isDrawing ? .visible : .hidden
            controller.becomeFirstResponder()
        }
    }
    @ObservationIgnored private let marks: Marks
    @ObservationIgnored private let picker = PKToolPicker()
    /// The page as it was last written down.
    @ObservationIgnored private var saved: PaperMarkup
    /// The pages the next one takes the place of. One that could not be read is not among them, and stays.
    @ObservationIgnored private var replaced: [UUID]
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private var pause: Task<Void, Never>?

    init(entry: Entry, title: String, marks: Marks) {
        self.entry = entry
        self.marks = marks
        let look = Look.now, passage = NotePaper(entry: entry, title: title)
        head = passage.head
        let found = Self.read(entry.sheets)
        replaced = found.map(\.id)
        var page = Self.joined(found.map(\.page)) ?? PaperMarkup(bounds: CGRect(x: 0, y: 0, width: Self.width, height: 0))
        var foot = page.contentsFoot
        if let note = entry.note {
            let height = page.insert(note, at: CGPoint(x: Self.margin, y: foot + 20))
            foot += height + 20
        }
        page.transformContent(CGAffineTransform(translationX: 0, y: head))
        // Always room for more: it grows each time it is opened.
        page.bounds = CGRect(x: 0, y: 0, width: Self.width, height: head + foot + 1600)
        passage.frame = page.bounds
        saved = page
        controller = PaperMarkupViewController(markup: page, supportedFeatureSet: .latest)
        controller.contentView = passage
        controller.overrideUserInterfaceStyle = look.paper.isDark ? .dark : .light
        controller.view.backgroundColor = look.paper.page
        controller.delegate = self
        picker.colorUserInterfaceStyle = look.paper.isDark ? .dark : .light
        picker.addObserver(controller)
        controller.pencilKitResponderState.activeToolPicker = picker
        controller.pencilKitResponderState.toolPickerVisibility = .visible
    }

    private static func read(_ sheets: [UUID]) -> [(id: UUID, page: PaperMarkup)] {
        sheets.compactMap { id in (try? PaperMarkup(dataRepresentation: Data(contentsOf: Sheets.file(id)))).map { (id, $0) } }
    }

    /// One below the other, as one. Nil with none.
    private static func joined(_ pages: [PaperMarkup]) -> PaperMarkup? {
        pages.dropFirst().reduce(pages.first) { whole, page in
            guard var whole else { return page }
            var page = page
            page.transformContent(CGAffineTransform(translationX: 0, y: whole.contentsFoot + 20))
            whole.append(contentsOf: page)
            return whole
        }
    }

    /// Puts words in the middle of what is seen, picked up and ready to be moved.
    func add(_ text: String) {
        var words = PaperMarkup(bounds: CGRect(x: 0, y: 0, width: Self.width, height: Self.width))
        words.insert(text, at: .zero)
        controller.markupEditViewController(MarkupEditViewController(supportedFeatureSet: .latest), insertNewContents: words)
    }

    func undo() { controller.undoManager?.undo(); look() }
    func redo() { controller.undoManager?.redo(); look() }

    private func look() {
        canUndo = controller.undoManager?.canUndo ?? false
        canRedo = controller.undoManager?.canRedo ?? false
    }

    func paperMarkupViewControllerDidChangeMarkup(_ controller: PaperMarkupViewController) {
        // The step to take back is there only once the change is over.
        Task { look() }
        // The hand has stopped: a page lost to a dead battery is a few strokes, not all of it.
        pause?.cancel()
        pause = Task {
            guard (try? await Task.sleep(for: .seconds(4))) != nil else { return }
            await save()
        }
    }

    /// Whether the page is safe. One at a time: the last one written is the one that stays.
    @discardableResult func save() async -> Bool {
        let before = last
        let task = Task { await before?.value; await write() }
        last = task
        await task.value
        return !hasFailed
    }

    private func write() async {
        hasFailed = false
        guard let now = controller.markup, now != saved else { return }
        do {
            var page = now
            page.transformContent(CGAffineTransform(translationX: 0, y: -head))
            let sheet = page.isBlank ? nil : try Sheets.keep(await page.dataRepresentation())
            guard marks.write(sheet, for: entry, replacing: replaced) else {
                if let sheet { try? FileManager.default.removeItem(at: Sheets.file(sheet)) }
                hasFailed = true
                return
            }
            replaced = sheet.map { [$0] } ?? []
            saved = now
        } catch {
            hasFailed = true
            NSLog("Page of notes not saved: %@", "\(error)")
        }
    }

    // MARK: Seen from the bookmark

    struct Preview { let image: UIImage, text: String? }

    private static let made = NSCache<NSString, Box>()
    private final class Box { let preview: Preview; init(_ preview: Preview) { self.preview = preview } }

    /// What is written on the page, without the blank around it.
    static func preview(_ sheets: [UUID], width: CGFloat) async -> Preview? {
        let isDark = Look.now.paper.isDark
        let key = "\(sheets) \(width) \(isDark)" as NSString
        if let box = made.object(forKey: key) { return box.preview }
        guard let page = joined(read(sheets).map(\.page)), !page.isBlank else { return nil }
        let scale = width / Self.width, content = page.contentsRenderFrame
        // The beginning is enough to know it by.
        let size = CGSize(width: width, height: min(ceil(content.height * scale) + 8, 170))
        let format = UIGraphicsImageRendererFormat.preferred()
        guard let context = CGContext(data: nil, width: Int(size.width * format.scale), height: Int(size.height * format.scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Core Graphics counts from the bottom, the page from the top.
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: format.scale * scale, y: -format.scale * scale)
        context.translateBy(x: 0, y: 4 - content.minY)
        await page.draw(in: context, frame: page.bounds, options: RenderingOptions(darkUserInterfaceStyle: isDark, layoutRightToLeft: false))
        guard let image = context.makeImage() else { return nil }
        let preview = Preview(image: UIImage(cgImage: image, scale: format.scale, orientation: .up), text: await page.indexableContent)
        made.setObject(Box(preview), forKey: key)
        return preview
    }
}

extension PaperMarkup {
    var isBlank: Bool { contentsRenderFrame.isNull || contentsRenderFrame.isEmpty }
    /// A box as wide as its words, in the type of the book. Returns how tall it is.
    @discardableResult mutating func insert(_ text: String, at origin: CGPoint) -> CGFloat {
        // Black also in the dark: a page is kept in the colours of the day and turned over when drawn.
        let text = NSAttributedString(string: text, attributes: [
            .font: UIFont(name: "IowanOldStyle-Roman", size: 24) ?? .systemFont(ofSize: 24), .foregroundColor: UIColor.black])
        let room = CGSize(width: NoteSheet.width - NoteSheet.margin * 2 - 20, height: .greatestFiniteMagnitude)
        let size = text.boundingRect(with: room, options: .usesLineFragmentOrigin, context: nil).size
        let frame = CGRect(origin: origin, size: CGSize(width: ceil(size.width) + 20, height: ceil(size.height) + 20))
        insertNewTextbox(attributedText: text, frame: frame)
        return frame.height
    }

    var contentsFoot: CGFloat { isBlank ? 0 : max(0, contentsRenderFrame.maxY) }
}

/// The paper under the notes: the passage at the top, as it is marked, then a page with dots to write along.
private final class NotePaper: UIView {
    let head: CGFloat

    init(entry: Entry, title: String) {
        let look = Look.now, size: CGFloat = 25, margin = NoteSheet.margin, width = NoteSheet.width - margin * 2
        let passage = Passage.of(entry, width: width + size, size: size, whole: true)
        let name = UILabel()
        name.text = title
        name.font = UIFont(name: "IowanOldStyle-Bold", size: 21) ?? .boldSystemFont(ofSize: 21)
        name.textColor = look.paper.accent
        name.accessibilityTraits = .header
        name.frame = CGRect(x: margin, y: 28, width: width, height: 30)
        let verses = UIImageView(image: passage.image)
        verses.frame.origin = CGPoint(x: margin - size / 2, y: 62)
        verses.isAccessibilityElement = true
        verses.accessibilityLabel = passage.text
        head = ceil(verses.frame.maxY) + 14
        super.init(frame: .zero)
        backgroundColor = look.paper.page
        let line = UIView(frame: CGRect(x: margin, y: head - 1, width: width, height: 1))
        line.backgroundColor = look.paper.ink.withAlphaComponent(0.16)
        let step: CGFloat = 28
        let dots = UIView(frame: CGRect(x: 0, y: head, width: NoteSheet.width, height: 0))
        dots.autoresizingMask = .flexibleHeight
        dots.backgroundColor = UIColor(patternImage: UIGraphicsImageRenderer(size: CGSize(width: step, height: step)).image { _ in
            look.paper.ink.withAlphaComponent(0.2).setFill()
            UIBezierPath(ovalIn: CGRect(x: step / 2 - 1, y: step / 2 - 1, width: 2, height: 2)).fill()
        })
        for view in [dots, line, name, verses] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError() }
}

struct NotePage: View {
    @State private var sheet: NoteSheet
    @State private var isAdding = false
    @State private var isWriting = false
    @State private var isClosing = false
    @State private var isLost = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    init(entry: Entry, title: String, marks: Marks) {
        _sheet = State(initialValue: NoteSheet(entry: entry, title: title, marks: marks))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                button("arrow.uturn.backward", "Annulla") { sheet.undo() }.disabled(!sheet.canUndo).opacity(sheet.canUndo ? 1 : 0.35)
                button("arrow.uturn.forward", "Ripeti") { sheet.redo() }.disabled(!sheet.canRedo).opacity(sheet.canRedo ? 1 : 0.35)
                Spacer()
                button(sheet.isDrawing ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle", "Disegna") { sheet.isDrawing.toggle() }
                    .accessibilityAddTraits(sheet.isDrawing ? .isSelected : [])
                button("textformat", "Aggiungi testo") { isWriting = true }
                button("plus", "Aggiungi forme") { isAdding = true }
                    .popover(isPresented: $isAdding) {
                        Additions(controller: sheet.controller).presentationCompactAdaptation(.popover)
                    }
                Button(action: close) {
                    Text("Fatto").font(.body.weight(.semibold)).padding(.horizontal, 8).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
                .disabled(isClosing)
            }
            .buttonStyle(PressedRow())
            .foregroundStyle(Color(BookText.accent))
            .padding(.horizontal, 12)
            Rectangle().fill(Color(BookText.ink).opacity(0.12)).frame(height: 1)
            Board(controller: sheet.controller).ignoresSafeArea(edges: .bottom)
        }
        .background(Color(BookLayout.paper))
        .accessibilityAction(.escape, close)
        .onChange(of: phase) { if phase != .active { keep() } }
        .sheet(isPresented: $isWriting, onDismiss: { sheet.controller.becomeFirstResponder() }) { Words(add: sheet.add) }
        .alert("La nota non è stata salvata", isPresented: $isLost) {
            Button("Riprova", action: close)
            Button("Resta sulla pagina", role: .cancel) {}
        } message: { Text("Controlla che sull’iPhone ci sia spazio libero.") }
    }

    private func button(_ image: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: image).font(.system(size: 18)).frame(width: 44, height: 44).contentShape(.rect) }
            .accessibilityLabel(name)
    }

    private func close() {
        isClosing = true
        // Words still being typed go on the page first.
        sheet.controller.view.endEditing(true)
        Task {
            if await sheet.save() { dismiss() } else { isLost = true }
            isClosing = false
        }
    }

    /// The app is leaving the screen, and iOS stops it soon after.
    private func keep() {
        var task = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask { end() }
        Task {
            await sheet.save()
            end()
        }
    }
}

private struct Board: UIViewControllerRepresentable {
    let controller: PaperMarkupViewController

    func makeUIViewController(context: Context) -> Holder { Holder(controller) }
    func updateUIViewController(_ holder: Holder, context: Context) {}

    /// Keeps the page as wide as the screen, also when the iPhone is folded, and brings the tools up.
    final class Holder: UIViewController {
        private let controller: PaperMarkupViewController
        private var width: CGFloat = 0

        init(_ controller: PaperMarkupViewController) {
            self.controller = controller
            super.init(nibName: nil, bundle: nil)
            addChild(controller)
            view.addSubview(controller.view)
            controller.didMove(toParent: self)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            // Larger than this, on the open iPhone, the verse alone would fill the screen.
            let page = min(view.bounds.width, NoteSheet.width * 1.15)
            controller.view.frame = CGRect(x: (view.bounds.width - page) / 2, y: 0, width: page, height: view.bounds.height)
            guard page > 0, page != width else { return }
            let top = width == 0 ? 0 : max(0, controller.contentVisibleFrame.minY)
            width = page
            controller.view.layoutIfNeeded()
            let fit = page / NoteSheet.width
            controller.zoomRange = fit...fit * 4
            controller.setContentVisibleFrame(CGRect(x: 0, y: top, width: NoteSheet.width, height: view.bounds.height / fit), animated: false)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            controller.becomeFirstResponder()
        }
    }
}

/// Where words are written before they go on the page: the system's own box comes with a word to delete first.
private struct Words: View {
    let add: (String) -> Void
    @State private var text = ""
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Annulla") { dismiss() }.frame(minHeight: 44)
                Spacer()
                Button("Aggiungi") { add(text.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() }
                    .fontWeight(.semibold).frame(minHeight: 44).disabled(isEmpty).opacity(isEmpty ? 0.35 : 1)
            }
            .foregroundStyle(Color(BookText.accent))
            TextEditor(text: $text)
                .font(.custom("IowanOldStyle-Roman", size: 20))
                .foregroundStyle(Color(BookText.ink))
                .scrollContentBackground(.hidden)
                .focused($isFocused)
                .accessibilityLabel("Testo da aggiungere")
        }
        .padding(16)
        .presentationBackground(Color(BookLayout.paper))
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(!isEmpty)
        .onAppear { isFocused = true }
    }

    private var isEmpty: Bool { text.allSatisfy(\.isWhitespace) }
}

/// Shapes and lines to put on the page: the system's own list.
private struct Additions: UIViewControllerRepresentable {
    let controller: PaperMarkupViewController

    func makeUIViewController(context: Context) -> MarkupEditViewController {
        var features = FeatureSet.latest
        features.remove(.text)
        let list = MarkupEditViewController(supportedFeatureSet: features)
        list.delegate = controller
        return list
    }

    func updateUIViewController(_ list: MarkupEditViewController, context: Context) {}
}
