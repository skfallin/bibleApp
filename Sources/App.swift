import SwiftUI

@main
struct BibbiaApp: App {
    var body: some Scene {
        WindowGroup {
            Book()
                .ignoresSafeArea()
                .background(Color(BookLayout.paper))
                .preferredColorScheme(.light)
        }
    }
}

private struct Book: UIViewRepresentable {
    func makeUIView(context: Context) -> BookView {
        // Bundled with the app: a missing file is a build error, not a runtime condition.
        let text = try! BookText.load(name: "Giovanni", resource: "riv-43")
        return BookView(text: text, title: "Giovanni")
    }

    func updateUIView(_ view: BookView, context: Context) {}
}
