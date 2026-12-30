import UIKit

/// The paper of the pages, with the inks that read well on it.
nonisolated enum Paper: String, CaseIterable {
    case ivory, white, sepia
    case night, slate, black

    static func all(dark: Bool) -> [Paper] { allCases.filter { $0.isDark == dark } }

    var isDark: Bool { self == .night || self == .slate || self == .black }

    var name: String {
        switch self {
        case .ivory: "Avorio"
        case .white: "Bianca"
        case .sepia: "Seppia"
        case .night: "Notte"
        case .slate: "Ardesia"
        case .black: "Nera"
        }
    }

    var page: UIColor {
        switch self {
        case .ivory: UIColor(red: 0.955, green: 0.918, blue: 0.862, alpha: 1)
        case .white: UIColor(red: 0.980, green: 0.978, blue: 0.970, alpha: 1)
        case .sepia: UIColor(red: 0.890, green: 0.815, blue: 0.690, alpha: 1)
        case .night: UIColor(red: 0.125, green: 0.108, blue: 0.095, alpha: 1)
        case .slate: UIColor(red: 0.155, green: 0.175, blue: 0.205, alpha: 1)
        case .black: UIColor(red: 0, green: 0, blue: 0, alpha: 1)
        }
    }

    /// Paper, a little lighter than the page it lies on.
    var card: UIColor {
        switch self {
        case .ivory: UIColor(red: 0.984, green: 0.962, blue: 0.922, alpha: 1)
        case .white: UIColor(red: 1, green: 1, blue: 1, alpha: 1)
        case .sepia: UIColor(red: 0.945, green: 0.885, blue: 0.780, alpha: 1)
        case .night: UIColor(red: 0.195, green: 0.170, blue: 0.150, alpha: 1)
        case .slate: UIColor(red: 0.225, green: 0.250, blue: 0.290, alpha: 1)
        case .black: UIColor(red: 0.110, green: 0.105, blue: 0.100, alpha: 1)
        }
    }

    var ink: UIColor {
        switch self {
        case .ivory, .white: UIColor(red: 0.17, green: 0.13, blue: 0.10, alpha: 1)
        case .sepia: UIColor(red: 0.20, green: 0.13, blue: 0.08, alpha: 1)
        case .night: UIColor(red: 0.880, green: 0.835, blue: 0.770, alpha: 1)
        case .slate: UIColor(red: 0.865, green: 0.885, blue: 0.910, alpha: 1)
        case .black: UIColor(red: 0.800, green: 0.780, blue: 0.750, alpha: 1)
        }
    }

    var accent: UIColor {
        switch self {
        case .ivory, .white: UIColor(red: 0.58, green: 0.25, blue: 0.17, alpha: 1)
        case .sepia: UIColor(red: 0.50, green: 0.18, blue: 0.11, alpha: 1)
        case .night, .black: UIColor(red: 0.900, green: 0.590, blue: 0.460, alpha: 1)
        case .slate: UIColor(red: 0.945, green: 0.680, blue: 0.540, alpha: 1)
        }
    }

    /// Of what lies above the page: on dark paper the ink is light and would glow.
    var shade: UIColor { isDark ? .black : ink }
}

nonisolated enum Typeface: String, CaseIterable {
    case iowan, charter, palatino, georgia, baskerville, avenir

    var name: String {
        switch self {
        case .iowan: "Iowan"
        case .charter: "Charter"
        case .palatino: "Palatino"
        case .georgia: "Georgia"
        case .baskerville: "Baskerville"
        case .avenir: "Avenir"
        }
    }

    var roman: String {
        switch self {
        case .iowan: "IowanOldStyle-Roman"
        case .charter: "Charter-Roman"
        case .palatino: "Palatino-Roman"
        case .georgia: "Georgia"
        case .baskerville: "Baskerville"
        case .avenir: "AvenirNext-Regular"
        }
    }

    var italic: String {
        switch self {
        case .iowan: "IowanOldStyle-Italic"
        case .charter: "Charter-Italic"
        case .palatino: "Palatino-Italic"
        case .georgia: "Georgia-Italic"
        case .baskerville: "Baskerville-Italic"
        case .avenir: "AvenirNext-Italic"
        }
    }

    var bold: String {
        switch self {
        case .iowan: "IowanOldStyle-Bold"
        case .charter: "Charter-Bold"
        case .palatino: "Palatino-Bold"
        case .georgia: "Georgia-Bold"
        case .baskerville: "Baskerville-Bold"
        case .avenir: "AvenirNext-Bold"
        }
    }
}

/// Room between the lines.
nonisolated enum Leading: String, CaseIterable {
    case tight, normal, wide

    var name: String {
        switch self {
        case .tight: "Stretta"
        case .normal: "Normale"
        case .wide: "Ampia"
        }
    }

    /// In sizes of the text.
    var space: CGFloat {
        switch self {
        case .tight: 0.15
        case .normal: 0.3
        case .wide: 0.55
        }
    }
}

/// The colour of what Jesus says, as in the Bibles that print it in red.
nonisolated enum JesusColor: String, CaseIterable {
    case normal, red, blue

    var name: String {
        switch self {
        case .normal: "Normale"
        case .red: "Rosso"
        case .blue: "Blu"
        }
    }

    /// None when his words are like the others.
    func ink(on paper: Paper) -> UIColor? {
        switch (self, paper) {
        case (.normal, _): nil
        case (.red, .ivory), (.red, .white): UIColor(red: 0.72, green: 0.06, blue: 0.10, alpha: 1)
        case (.red, .sepia): UIColor(red: 0.62, green: 0.03, blue: 0.07, alpha: 1)
        case (.red, .night), (.red, .black): UIColor(red: 0.980, green: 0.440, blue: 0.430, alpha: 1)
        case (.red, .slate): UIColor(red: 1, green: 0.520, blue: 0.510, alpha: 1)
        case (.blue, .ivory), (.blue, .white): UIColor(red: 0.09, green: 0.27, blue: 0.68, alpha: 1)
        case (.blue, .sepia): UIColor(red: 0.06, green: 0.21, blue: 0.56, alpha: 1)
        case (.blue, .night), (.blue, .black): UIColor(red: 0.520, green: 0.710, blue: 1, alpha: 1)
        case (.blue, .slate): UIColor(red: 0.580, green: 0.760, blue: 1, alpha: 1)
        }
    }
}

nonisolated enum Appearance: String, CaseIterable {
    case light, dark, system

    var name: String {
        switch self {
        case .light: "Chiara"
        case .dark: "Scura"
        case .system: "Automatica"
        }
    }
}

/// How the pages are set.
nonisolated struct Look: Hashable {
    var typeface = Typeface.iowan
    var leading = Leading.normal
    var paper = Paper.ivory
    var jesus = JesusColor.normal

    @MainActor private static let chosen = Chosen()
    /// What buttons and cards are coloured after. Observed, so views that read a colour follow it.
    @MainActor static var now: Look {
        get { chosen.look }
        set { if newValue != chosen.look { chosen.look = newValue } }
    }
}

@Observable private final class Chosen {
    var look = Look()
}
