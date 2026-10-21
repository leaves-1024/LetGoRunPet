import SwiftUI

// MARK: - 十六进制颜色初始化

extension Color {
    /// 支持 "#RRGGBB" / "RRGGBB" / "#RGB" / "#RRGGBBAA"，大小写不限；
    /// 无法解析时回退为黑色，避免崩溃。
    init(hex: String) {
        let raw = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")

        var value: UInt64 = 0
        _ = Scanner(string: raw).scanHexInt64(&value)

        let r: Double
        let g: Double
        let b: Double
        let a: Double

        switch raw.count {
        case 3: // RGB (12-bit)
            r = Double((value >> 8) & 0xF) / 15.0
            g = Double((value >> 4) & 0xF) / 15.0
            b = Double(value & 0xF) / 15.0
            a = 1.0
        case 6: // RRGGBB
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
            a = 1.0
        case 8: // RRGGBBAA
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
            a = Double(value & 0xFF) / 255.0
        default:
            r = 0; g = 0; b = 0; a = 1
        }

        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

// MARK: - 全局色板

extension Color {
    /// 页面底色
    static let stage = Color(hex: "#EFEBE3")
    /// 卡片底色
    static let card = Color(hex: "#FBF9F4")
    /// 主文字
    static let text = Color(hex: "#33302A")
    /// 次要文字 / 已完成态
    static let textSecondary = Color(hex: "#8A8174")
    /// 强调色（按钮、进度条、选中态）
    static let accent = Color(hex: "#5F7360")
    /// 分隔线 / 描边
    static let rule = Color(hex: "#DDD6C8")
}

// MARK: - 版式常量

enum Layout {
    /// 卡片圆角
    static let cardRadius: CGFloat = 12
    /// 页面左右安全边距
    static let pagePadding: CGFloat = 16
}
