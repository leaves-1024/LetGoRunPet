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
