import SwiftUI
import WebKit

/// The faces of Winkfold (MIT licence, in Resources/Avatars).
enum Avatars {
    static let all: [(id: String, name: String)] = [
        ("tabby-cat", "Gatto"), ("floppy-dog", "Cane"),
        ("flower-bob", "Caschetto con fiore"), ("copper-side-part", "Capelli ramati con la riga"),
        ("swept-bun", "Chignon e occhiali a farfalla"), ("square-frames", "Occhiali quadrati"),
        ("yellow-bow", "Coda con fiocco giallo"), ("golden-quiff", "Ciuffo biondo"),
        ("round-frames", "Chignon e occhiali tondi"), ("chestnut-fringe", "Frangia castana"),
        ("silver-bun", "Chignon grigio"), ("felt-fedora", "Cappello di feltro"),
        ("blue-boater", "Paglietta con nastro blu"), ("green-helmet", "Casco verde"),
        ("crown-tuft", "Un ciuffetto in testa"), ("warm-receding", "Capelli corti e fronte alta"),
        ("blissful", "Faccina beata"), ("sparkling", "Faccina con occhi a stella"),
        ("winking", "Faccina che fa l’occhiolino"), ("sunglasses", "Faccina con occhiali da sole"),
        ("heart-eyes", "Faccina con occhi a cuore"), ("smirking", "Faccina furba"),
        ("shy", "Faccina timida"), ("laughing-tear", "Faccina che ride fino alle lacrime"),
    ]

    static func file(_ name: String, _ kind: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: kind, subdirectory: "Avatars")
    }

    static let images = Dictionary(uniqueKeysWithValues: all.map { face in
        (face.id, file(face.id, "png").flatMap { UIImage(contentsOfFile: $0.path) } ?? UIImage())
    })
}

struct Avatar: View {
    let id: String
    /// Blinks and smiles. One at a time: each is a small web page.
    var isAlive = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(uiImage: Avatars.images[id] ?? UIImage())
            .resizable()
            .scaledToFit()
            .opacity(isAlive && !reduceMotion ? 0 : 1)
            .overlay { if isAlive, !reduceMotion { LiveAvatar(id: id).id(id) } }
            .accessibilityHidden(true)
    }
}

/// The still picture stays until the moving one is ready.
private struct LiveAvatar: View {
    let id: String
    @State private var isReady = false

    var body: some View {
        ZStack {
            Image(uiImage: Avatars.images[id] ?? UIImage()).resizable().scaledToFit().opacity(isReady ? 0 : 1)
            WebFace(id: id, isReady: $isReady).opacity(isReady ? 1 : 0)
        }
    }
}

private struct WebFace: UIViewRepresentable {
    let id: String
    @Binding var isReady: Bool

    final class Coordinator: NSObject, WKNavigationDelegate {
        var done: () -> Void = {}
        func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { done() }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.isUserInteractionEnabled = false
        view.navigationDelegate = context.coordinator
        context.coordinator.done = { isReady = true }
        if let file = Avatars.file(id, "svg"), let svg = try? String(contentsOf: file, encoding: .utf8) {
            view.loadHTMLString("""
                <meta name="viewport" content="width=device-width">
                <style>html,body{margin:0;background:transparent}svg{display:block;width:100vw;height:100vh}</style>\(svg)
                """, baseURL: nil)
        }
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}
