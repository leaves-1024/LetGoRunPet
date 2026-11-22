//
//  CardSurface.swift
//  LetGoRunPet
//
//  统一的卡片底：内边距 + 圆角 + 描边，只写一次。
//  以前 AccountView / ProfileView 各自手抄四五份同样的 padding / cornerRadius / overlay，
//  改一个角半径要改八九处，还容易漏。
//

import SwiftUI

struct CardSurface: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.themeCard)
            .cornerRadius(cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(Color.themeBorder, lineWidth: 2)
            )
    }
}

extension View {
    func cardSurface(padding: CGFloat = 16, cornerRadius: CGFloat = 20) -> some View {
        modifier(CardSurface(padding: padding, cornerRadius: cornerRadius))
    }
}

// MARK: - 无描边卡片

/// 「我的」页用的卡片底：不描边，只靠底色明度差 + 极轻的投影分层。
/// 老 `cardSurface` 的 2px 描边在整页都是时会有明显的线框感，故新增一套，
/// 其余页面继续用旧样式，互不影响。
struct SoftCard: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 22

    /// 暖白而非主题卡的米色：主题卡（#FFF8E7）和页面底（#EFF7E6）明度太接近，
    /// 去掉描边后就分不出层次了
    private let surface = Color(hex: "#FFFDF7")

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(surface)
            )
            .shadow(color: Color.themeText.opacity(0.07), radius: 12, x: 0, y: 5)
    }
}

extension View {
    func softCard(padding: CGFloat = 16, cornerRadius: CGFloat = 22) -> some View {
        modifier(SoftCard(padding: padding, cornerRadius: cornerRadius))
    }
}
