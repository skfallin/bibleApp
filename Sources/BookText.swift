import UIKit

extension NSAttributedString.Key {
    /// Chapter * 1000 + verse.
    static let verse = NSAttributedString.Key("bibbia.verse")
}

enum BookText {
    static let ink = UIColor(red: 0.17, green: 0.13, blue: 0.10, alpha: 1)
    static let accent = UIColor(red: 0.58, green: 0.25, blue: 0.17, alpha: 1)

    /// Removes the source file's numbering notes, such as "(H26-34)".
    static func clean(_ verse: String) -> String {
        verse.replacing(/\s*\([HG]\d+-\d+\)\s*/, with: " ").trimmingCharacters(in: .whitespaces)
    }

    static func load(name: String, resource: String, size: CGFloat = 18) throws -> NSAttributedString {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let chapters = try JSONDecoder().decode([[String]].self, from: Data(contentsOf: url))
        return compose(name: name, chapters: chapters, size: size)
    }

    static func compose(name: String, chapters: [[String]], size: CGFloat) -> NSAttributedString {
        let font = UIFont(name: "IowanOldStyle-Roman", size: size) ?? .systemFont(ofSize: size)
        let display = UIFont(name: "IowanOldStyle-Roman", size: size * 2) ?? font
        let numeral = UIFont(name: "IowanOldStyle-Bold", size: size * 0.6) ?? font

        let title = NSMutableParagraphStyle()
        title.alignment = .center
        title.paragraphSpacing = size * 0.6
        let heading = NSMutableParagraphStyle()
        heading.alignment = .center
        heading.paragraphSpacingBefore = size * 1.2
        heading.paragraphSpacing = size * 0.4
        let body = NSMutableParagraphStyle()
        body.alignment = .justified
        body.hyphenationFactor = 0.9
        body.lineSpacing = size * 0.3

        let out = NSMutableAttributedString(
            string: name + "\n", attributes: [.font: display, .foregroundColor: ink, .paragraphStyle: title])
        for (c, verses) in chapters.enumerated() {
            let first = (c + 1) * 1000 + 1
            out.append(NSAttributedString(string: "\(c + 1)\n", attributes: [
                .font: font.withSize(size * 1.45), .foregroundColor: accent, .paragraphStyle: heading, .verse: first]))
            for (v, verse) in verses.enumerated() {
                let id = first + v
                if v > 0 {
                    // Narrow no-break space keeps the number with its first word.
                    out.append(NSAttributedString(string: "\(v + 1)\u{202F}", attributes: [
                        .font: numeral, .foregroundColor: accent, .baselineOffset: size * 0.32,
                        .paragraphStyle: body, .verse: id]))
                }
                out.append(NSAttributedString(string: clean(verse) + (v == verses.count - 1 ? "\n" : " "), attributes: [
                    .font: font, .foregroundColor: ink, .paragraphStyle: body, .verse: id,
                    .languageIdentifier: "it"]))
            }
        }
        return out
    }
}
