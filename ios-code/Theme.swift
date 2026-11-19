//
//  Theme.swift
//  LetGoRunPet
//
//  v4 default palette preserved as Garden; three optional variants.
//  Themes are read through Color.theme* so existing v4 views do not change.
//

import SwiftUI

// MARK: - Hex

extension Color {
    /// 支持 "#EFF7E6" 或 "EFF7E6" 两种写法
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)

        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
        } else {
            r = 0; g = 0; b = 0
        }
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Theme

enum AppTheme: String, CaseIterable, Identifiable, Codable {
    case garden
    case sunset
    case arcade
    case blossom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .garden: return "Garden"
        case .sunset: return "Sunset"
        case .arcade: return "Arcade"
        case .blossom: return "Blossom"
        }
    }

    var subtitle: String {
        switch self {
        case .garden: return "Cozy green"
        case .sunset: return "Warm paper"
        case .arcade: return "Blue ink"
        case .blossom: return "Soft rose"
        }
    }

    var localizedTitle: String { L10n.string(title) }
}

struct ThemePalette {
    let bg: Color
    let card: Color
    let green: Color
    let yellow: Color
    let text: Color
    let border: Color
    let forest: Color
    let cream: Color
    let sage: Color
    let coral: Color

    static func forTheme(_ theme: AppTheme) -> ThemePalette {
        switch theme {
        case .garden:
            // v4 default "Cozy Deco" palette
            return ThemePalette(
                bg: Color(hex: "#EFF7E6"), card: Color(hex: "#FFF8E7"),
                green: Color(hex: "#5BB28A"), yellow: Color(hex: "#F6C453"),
                text: Color(hex: "#4B3F36"), border: Color(hex: "#C9A27A"),
                forest: Color(hex: "#4B3F36"), cream: Color(hex: "#FFF8E7"),
                sage: Color(hex: "#DCEFD2"), coral: Color(hex: "#E88A6A")
            )
        case .sunset:
            return ThemePalette(
                bg: Color(hex: "#FAF7F2"), card: Color(hex: "#FFFFFF"),
                green: Color(hex: "#C2410C"), yellow: Color(hex: "#F59E0B"),
                text: Color(hex: "#431407"), border: Color(hex: "#FED7AA"),
                forest: Color(hex: "#17110E"), cream: Color(hex: "#FFF7ED"),
                sage: Color(hex: "#FED7AA"), coral: Color(hex: "#DC2626")
            )
        case .arcade:
            return ThemePalette(
                bg: Color(hex: "#F8FAFC"), card: Color(hex: "#FFFFFF"),
                green: Color(hex: "#2563EB"), yellow: Color(hex: "#FACC15"),
                text: Color(hex: "#0F172A"), border: Color(hex: "#E2E8F0"),
                forest: Color(hex: "#0F172A"), cream: Color(hex: "#E0F2FE"),
                sage: Color(hex: "#BAE6FD"), coral: Color(hex: "#EF4444")
            )
        case .blossom:
            return ThemePalette(
                bg: Color(hex: "#FDFAFB"), card: Color(hex: "#FFFFFF"),
                green: Color(hex: "#9D174D"), yellow: Color(hex: "#F59E0B"),
                text: Color(hex: "#500724"), border: Color(hex: "#FBCFE8"),
                forest: Color(hex: "#1A0F14"), cream: Color(hex: "#FCE7F3"),
                sage: Color(hex: "#F7DCE7"), coral: Color(hex: "#E11D48")
            )
        }
    }
}

final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published private(set) var current: AppTheme

    private init() {
        let raw = UserDefaults.standard.string(forKey: "appTheme") ?? AppTheme.garden.rawValue
        current = AppTheme(rawValue: raw) ?? .garden
    }

    func apply(_ raw: String) {
        let theme = AppTheme(rawValue: raw) ?? .garden
        if theme != current { current = theme }
    }

    func apply(_ theme: AppTheme) {
        if theme != current { current = theme }
    }
}

// MARK: - Tokens used by v4 views

extension Color {
    static var themeBg: Color { ThemePalette.forTheme(ThemeManager.shared.current).bg }
    static var themeCard: Color { ThemePalette.forTheme(ThemeManager.shared.current).card }
    static var themeGreen: Color { ThemePalette.forTheme(ThemeManager.shared.current).green }
    static var themeYellow: Color { ThemePalette.forTheme(ThemeManager.shared.current).yellow }
    static var themeText: Color { ThemePalette.forTheme(ThemeManager.shared.current).text }
    static var themeBorder: Color { ThemePalette.forTheme(ThemeManager.shared.current).border }
    static var themeForest: Color { ThemePalette.forTheme(ThemeManager.shared.current).forest }
    static var themeCream: Color { ThemePalette.forTheme(ThemeManager.shared.current).cream }
    static var themeSage: Color { ThemePalette.forTheme(ThemeManager.shared.current).sage }
    static var themeCoral: Color { ThemePalette.forTheme(ThemeManager.shared.current).coral }
}

// MARK: - Type

extension Font {
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}

// MARK: - Minimal localization helper

enum L10n {
    private static var languageCode: String {
        UserDefaults.standard.string(forKey: "appLanguage") ?? "zh-Hant"
    }

    static var isChinese: Bool {
        languageCode.lowercased().hasPrefix("zh")
    }

    static var bundle: Bundle {
        let identifier = languageCode.lowercased()
        let name: String
        if identifier.hasPrefix("en") { name = "en" }
        else if identifier.contains("hans") { name = "zh-Hans" }
        else { name = "zh-Hant" }
        if let path = Bundle.main.path(forResource: name, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: nil, bundle: bundle, value: key, comment: "")
    }

    static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: string(key), arguments: args)
    }
}
