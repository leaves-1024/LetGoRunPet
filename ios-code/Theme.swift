//
//  Theme.swift
//  LetGoRunPet
//
//  v4 default palette preserved as Garden; three optional variants.
//  Themes are read through Color.theme* so existing v4 views do not change.
//
//  ─────────────────────────────────────────────────────────────
//  我的页 / 全局视觉规范（2026-11 定稿）
//
//  用途                    token                   取值
//  页面背景                 themeBg                 #EFF7E6（浅绿）
//  卡片底                   themeSurface            #FFFDF7（暖白）
//  主题卡（旧页面用）        themeCard               #FFF8E7（米色）
//  主文字                   themeText               #4B3F36
//  次文字（邮箱、经验值）     themeTextSecondary      themeText 60%
//  标签（指标名、月份）       themeTextTertiary       themeText 50%
//  单位 / 图例 / 星期        themeTextQuaternary     themeText 42%
//  分隔线                   themeHairline           themeText 6%
//  箭头                     themeChevron            themeText 30%
//  主题强调绿                themeGreen              #5BB28A
//  经验条底轨                themeExpTrack           themeGreen 12%
//  热力图空格               themeHeatmapEmpty       themeText 7%
//  卡片投影                 themeShadow             themeText 4%（blur 8, y 2）
//  危险操作                 themeDanger             #D9615A
//
//  规矩：新页面只用 token，不写字面色值和魔法百分比；
//  要整体调色调，改这一组就够，其它文件不用动。
//  ─────────────────────────────────────────────────────────────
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

    // MARK: 我的页视觉规范（2026-11 定稿，改外观优先只改这一组）

    /// 卡片底：暖白。比主题卡的米色（#FFF8E7）更浅，才能和浅绿页面底拉出层次
    static var themeSurface: Color { Color(hex: "#FFFDF7") }
    /// 危险操作红：比系统红低饱和一档，和治愈绿同框不刺眼
    static var themeDanger: Color { Color(hex: "#D9615A") }

    /// 次文字（邮箱、经验值）：主文字 60%
    static var themeTextSecondary: Color { themeText.opacity(0.6) }
    /// 标签文字（指标名、月份）：主文字 50%
    static var themeTextTertiary: Color { themeText.opacity(0.5) }
    /// 单位 / 图例 / 星期：主文字 42%
    static var themeTextQuaternary: Color { themeText.opacity(0.42) }
    /// 分隔线：主文字 6%
    static var themeHairline: Color { themeText.opacity(0.06) }
    /// 箭头：主文字 30%
    static var themeChevron: Color { themeText.opacity(0.3) }

    /// 经验条底轨：主题绿 12%
    static var themeExpTrack: Color { themeGreen.opacity(0.12) }
    /// 热力图「没有记录」的空格：主文字 7%
    static var themeHeatmapEmpty: Color { themeText.opacity(0.07) }
    /// 卡片投影：主文字 4%（配合 blur 8 / y 2）
    static var themeShadow: Color { themeText.opacity(0.04) }
}

// MARK: - Type

extension Font {
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}

