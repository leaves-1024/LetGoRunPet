//
//  FocusView.swift
//  LetGoRunPet
//
//  专注页（负责人：Yin）
//  第一周只做静态骨架，倒计时逻辑后面再接。
//

import SwiftUI

struct FocusView: View {
    var body: some View {
        ZStack {
            // 浅草绿背景
            Color.themeBg
                .ignoresSafeArea()

            VStack(spacing: 24) {
                // 顶部标题
                Text("专注")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                Spacer()

                // 巨大倒计时环
                ZStack {
                    // 底环
                    Circle()
                        .stroke(Color.themeBorder.opacity(0.35), lineWidth: 20)

                    // 进度环（假进度，之后接真倒计时）
                    Circle()
                        .trim(from: 0, to: 0.72)
                        .stroke(
                            Color.themeGreen,
                            style: StrokeStyle(lineWidth: 20, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))

                    // 时间文字
                    VStack(spacing: 8) {
                        Text("25:00")
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .foregroundColor(Color.themeText)

                        Text("专注时间")
                            .font(.system(.footnote, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.6))
                    }
                }
                .frame(width: 270, height: 270)

                Spacer()

                // 底部按钮：开始 / 结束
                HStack(spacing: 16) {
                    // 开始
                    Button(action: {
                        // 占位：之后开始倒计时
                    }) {
                        Text("开始")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeCard)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.themeGreen)
                            .cornerRadius(20)
                    }

                    // 结束
                    Button(action: {
                        // 占位：之后结束本次专注
                    }) {
                        Text("结束")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.themeCard)
                            .cornerRadius(20)
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .stroke(Color.themeBorder, lineWidth: 2)
                            )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
        }
    }
}

struct FocusView_Previews: PreviewProvider {
    static var previews: some View {
        FocusView()
    }
}
