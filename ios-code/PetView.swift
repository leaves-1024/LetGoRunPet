//
//  PetView.swift
//  LetGoRunPet
//
//  伙伴（宠物）页（负责人：Leaves）
//

import SwiftUI
import UIKit

struct PetView: View {
    @EnvironmentObject var store: AppStore

    /// 头像点击缩放（1.0 ↔ 1.1）
    @State private var avatarScale: CGFloat = 1.0

    /// 升级庆祝横幅
    @State private var showLevelUp = false

    /// 上一次看到的等级（只在升级时弹，降级/重建不误触）
    @State private var lastKnownLevel = 0

    var body: some View {
        ZStack {
            // 浅草绿背景
            Color.themeBg
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {

                    Spacer(minLength: 12)

                    // 大宠物头像（先用 🐾 代替）
                    Text("🐾")
                        .font(.system(size: 96))
                        .frame(width: 200, height: 200)
                        .background(Color.themeYellow)
                        .cornerRadius(100)          // 圆形 = 正方形 + 超大圆角
                        .overlay(
                            RoundedRectangle(cornerRadius: 100)
                                .stroke(Color.themeBorder, lineWidth: 3)
                        )
                        // 点击：spring 放大到 1.1 倍再回弹 + 触觉反馈
                        .scaleEffect(avatarScale)
                        .onTapGesture {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) {
                                avatarScale = 1.1
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
                                    avatarScale = 1.0
                                }
                            }
                        }

                    // 名字
                    Text(store.pet.name)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)

                    // 等级徽章
                    Text("Lv.\(store.pet.level)")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.themeGreen)
                        .cornerRadius(14)

                    // 经验条卡片
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("经验值")
                                .font(.system(.body, design: .rounded).weight(.semibold))
                                .foregroundColor(Color.themeText)

                            Spacer()

                            Text("\(store.pet.exp) / \(store.pet.maxExp)")
                                .font(.system(.footnote, design: .rounded))
                                .foregroundColor(Color.themeText.opacity(0.7))
                        }

                        ProgressView(value: Double(store.pet.exp), total: Double(store.pet.maxExp))
                            .tint(Color.themeGreen)   // 经验条用主色
                            // 经验变化平滑过渡
                            .animation(.easeInOut(duration: 0.5), value: store.pet.exp)
                    }
                    .padding(18)
                    .background(Color.themeCard)
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.themeBorder, lineWidth: 2)
                    )

                    // 快乐值卡片
                    HStack {
                        Text("😊 快乐值")
                            .font(.system(.body, design: .rounded).weight(.semibold))
                            .foregroundColor(Color.themeText)

                        Spacer()

                        Text("\(store.pet.happiness)")
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeGreen)
                    }
                    .padding(18)
                    .background(Color.themeCard)
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.themeBorder, lineWidth: 2)
                    )

                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 20)
            }

            // 升级庆祝：弹一下再淡出，不打断页面
            if showLevelUp {
                levelUpBanner
                    .transition(.scale.combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .onAppear {
            lastKnownLevel = store.pet.level
        }
        .onChange(of: store.pet.level) { newLevel in
            guard newLevel > lastKnownLevel else {
                lastKnownLevel = newLevel
                return
            }
            lastKnownLevel = newLevel
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                showLevelUp = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                withAnimation(.easeOut(duration: 0.3)) {
                    showLevelUp = false
                }
            }
        }
    }

    // MARK: - 升级横幅

    private var levelUpBanner: some View {
        VStack(spacing: 8) {
            Text("🎉")
                .font(.system(size: 44))

            Text("升级啦！Lv.\(store.pet.level)")
                .font(.system(.title2, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeCard)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .background(Color.themeGreen)
        .cornerRadius(28)
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .stroke(Color.themeBorder, lineWidth: 3)
        )
        .shadow(color: Color.themeText.opacity(0.2), radius: 12, y: 6)
    }
}

struct PetView_Previews: PreviewProvider {
    static var previews: some View {
        PetView()
            .environmentObject(AppStore())
    }
}
