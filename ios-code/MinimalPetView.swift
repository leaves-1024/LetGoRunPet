//
//  MinimalPetView.swift
//  LetGoRunPet
//
//  极简「日系白团子」：纯 SwiftUI 绘制，用于和官方灰模对比测试。
//  不描边、只用柔和渐变与极淡阴影。
//

import SwiftUI

struct MinimalPetView: View {
    /// 是否处于按下状态（由 PetView 的点击交互驱动）
    let isPressed: Bool

    // 配色
    private let bodyTop = Color(hex: "#FFFFFF")
    private let bodyBottom = Color(hex: "#E5E5E5")
    private let headTop = Color(hex: "#FFFFFF")
    private let headBottom = Color(hex: "#EDEDED")
    private let ink = Color(hex: "#4A4A4A")
    private let blush = Color(hex: "#F5D2D2")

    var body: some View {
        ZStack {
            // 底部投影
            Ellipse()
                .fill(Color.black.opacity(0.07))
                .frame(width: 150, height: 22)
                .blur(radius: 9)
                .offset(y: 150)

            // 身体：布丁 / 水滴形
            PuddingBodyShape()
                .fill(
                    LinearGradient(
                        colors: [bodyTop, bodyBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 180, height: 200)
                .offset(y: 45)
                .shadow(color: .black.opacity(0.07), radius: 10, y: 6)

            // 头部
            headView
                .offset(y: -95)        // ← 头部位置初始值（微调这里）
        }
        .frame(width: 260, height: 360)
    }

    // MARK: - 头部

    private var headView: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [headTop, headBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 130, height: 130)
                .shadow(color: .black.opacity(0.06), radius: 8, y: 4)

            // 极淡腮红
            HStack(spacing: 58) {
                Ellipse()
                    .fill(blush.opacity(0.55))
                    .frame(width: 18, height: 10)

                Ellipse()
                    .fill(blush.opacity(0.55))
                    .frame(width: 18, height: 10)
            }
            .offset(y: 20)

            // 眼睛：常态是两点，按下变成 ^ ^
            if isPressed {
                HStack(spacing: 30) {
                    ClosedEyeShape()
                        .stroke(ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 16, height: 8)

                    ClosedEyeShape()
                        .stroke(ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 16, height: 8)
                }
                .offset(y: -6)
            } else {
                HStack(spacing: 34) {
                    Circle()
                        .fill(ink)
                        .frame(width: 8, height: 8)

                    Circle()
                        .fill(ink)
                        .frame(width: 8, height: 8)
                }
                .offset(y: -4)
            }
        }
    }
}

// MARK: - 形状

/// 布丁 / 水滴形：顶部略窄、底部圆润
struct PuddingBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: rect.midX, y: rect.minY))

        // 右侧：先向外鼓出，再收到底部
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.72),
            control1: CGPoint(x: rect.midX + w * 0.24, y: rect.minY + h * 0.04),
            control2: CGPoint(x: rect.maxX, y: rect.minY + h * 0.42)
        )

        // 右下到底部中点
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.maxY),
            control1: CGPoint(x: rect.maxX, y: rect.maxY),
            control2: CGPoint(x: rect.midX + w * 0.26, y: rect.maxY)
        )

        // 底部中点回到左下
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + h * 0.72),
            control1: CGPoint(x: rect.midX - w * 0.26, y: rect.maxY),
            control2: CGPoint(x: rect.minX, y: rect.maxY)
        )

        // 左上回到顶点
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control1: CGPoint(x: rect.minX, y: rect.minY + h * 0.42),
            control2: CGPoint(x: rect.midX - w * 0.24, y: rect.minY + h * 0.04)
        )

        path.closeSubpath()
        return path
    }
}

/// 闭眼弧线 ^
struct ClosedEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.minY)
        )
        return path
    }
}

// MARK: - Preview

struct MinimalPetView_Previews: PreviewProvider {
    static var previews: some View {
        HStack(spacing: 30) {
            MinimalPetView(isPressed: false)
            MinimalPetView(isPressed: true)
        }
        .padding()
        .background(Color.themeBg)
    }
}
