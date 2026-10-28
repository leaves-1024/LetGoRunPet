//
//  Theme.swift
//  LetGoRunPet
//
//  全局配色（Cozy Deco 动森慢生活风）
//

import SwiftUI

// MARK: - 十六进制转 Color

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
            // 解析失败兜底为黑色
            r = 0; g = 0; b = 0
        }
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - 主题色（Cozy Deco）

extension Color {
    /// 背景：浅草绿
    static let themeBg = Color(hex: "#EFF7E6")
    /// 卡片：奶油黄
    static let themeCard = Color(hex: "#FFF8E7")
    /// 主色 / 按钮：草绿
    static let themeGreen = Color(hex: "#5BB28A")
    /// 点缀：暖黄
    static let themeYellow = Color(hex: "#F6C453")
    /// 文字：深棕
    static let themeText = Color(hex: "#4B3F36")
    /// 木色边框
    static let themeBorder = Color(hex: "#C9A27A")
}
