//
//  PetView.swift
//  LetGoRunPet
//
//  伙伴（宠物）页（负责人：Leaves）
//  动森风重构：双状态表情 + 气泡 + 音效 + 相册自定义 + 断签日记
//

import SwiftUI
import UIKit
import AudioToolbox
import PhotosUI

struct PetView: View {
    @EnvironmentObject var store: AppStore

    // MARK: - 互动状态

    /// 猫咪表情状态：🐱 ↔ 😸
    @State private var isHappy = false

    /// 点击回弹缩放
    @State private var tapScale: CGFloat = 1.0

    /// 待机呼吸动画
    @State private var isBreathing = false

    // MARK: - 气泡

    @State private var bubbleText = "今天也要加油哦！"
    @State private var bubbleID = UUID()

    /// 超过 24 小时没回来时的天数，等第一次点击再揭晓
    @State private var pendingAbsenceDays: Int?

    // MARK: - 自定义头像

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var customImage: UIImage?

    // MARK: - 升级

    @State private var showLevelUp = false
    @State private var lastKnownLevel = 0

    // MARK: - 断签记录

    @AppStorage("lastOpenDate") private var lastOpenDate: Double = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // 云朵 + 山丘
            CozyBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    // 给右上角「自定义」按钮留位置
                    Spacer(minLength: 52)

                    // 对话气泡（在宠物上方）
                    CozySpeechBubble(text: bubbleText)
                        .id(bubbleID)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                        .padding(.horizontal, 24)

                    // 宠物本体：😸 双状态 / 自定义图片
                    petAvatar
                        .onTapGesture { handlePetTap() }

                    // 名字 + 等级
                    VStack(spacing: 8) {
                        Text(store.pet.name)
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)

                        Text("Lv.\(store.pet.level)")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeCard)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.themeGreen)
                            .cornerRadius(14)
                    }

                    expCard
                    happinessCard

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 20)
            }

            // 右上角：相册自定义头像
            PhotosPicker(selection: $selectedPhoto, matching: .images) {
                Image(systemName: "photo")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color.themeText)
                    .frame(width: 44, height: 44)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.themeBorder, lineWidth: 2)
                    )
                    .shadow(color: Color.themeText.opacity(0.1), radius: 6, y: 3)
            }
            .accessibilityLabel("自定义宠物图片")
            .padding(.top, 10)
            .padding(.trailing, 20)
        }
        // 升级庆祝：居中弹一下再淡出
        .overlay {
            if showLevelUp {
                levelUpBanner
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .onAppear {
            lastKnownLevel = store.pet.level
            startBreathing()
            prepareDiaryAndRecordOpen()
            bubbleText = timeGreeting()
            bubbleID = UUID()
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
        .onChange(of: selectedPhoto) { newItem in
            guard let newItem else { return }
            loadPhoto(newItem)
        }
    }

    // MARK: - 宠物头像

    private var petAvatar: some View {
        ZStack {
            Circle()
                .fill(Color.themeYellow)
                .frame(width: 210, height: 210)
                .shadow(color: Color.themeText.opacity(0.14), radius: 18, y: 10)

            if let customImage {
                Image(uiImage: customImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 210, height: 210)
                    .clipShape(Circle())
            } else {
                Text(isHappy ? "😸" : "🐱")
                    .font(.system(size: 116))
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay(
            Circle()
                .stroke(Color.themeBorder, lineWidth: 3)
        )
        // 呼吸 1.0 ↔ 1.03，点击时再叠一点回弹
        .scaleEffect((isBreathing ? 1.03 : 1.0) * tapScale)
        .contentShape(Circle())
        .accessibilityLabel(customImage == nil ? "宠物，点一下互动" : "自定义宠物图片，点一下互动")
    }

    // MARK: - 经验条

    private var expCard: some View {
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

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.themeBorder.opacity(0.18))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.themeGreen.opacity(0.45), Color.themeGreen],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: expProgress * geometry.size.width)
                }
            }
            .frame(height: 12)
            .animation(.easeInOut(duration: 0.5), value: store.pet.exp)
        }
        .padding(18)
        .background(Color.themeCard)
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
        .shadow(color: Color.themeText.opacity(0.06), radius: 8, y: 4)
    }

    /// 经验条比例，锁定在 0...1
    private var expProgress: CGFloat {
        guard store.pet.maxExp > 0 else { return 0 }
        return CGFloat(min(1, max(0, Double(store.pet.exp) / Double(store.pet.maxExp))))
    }

    // MARK: - 快乐值

    private var happinessCard: some View {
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
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
        .shadow(color: Color.themeText.opacity(0.06), radius: 8, y: 4)
    }

    // MARK: - 互动

    private func handlePetTap() {
        // 系统音效 1104 + 轻触觉
        AudioServicesPlaySystemSound(1104)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        // 点击回弹
        withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) {
            tapScale = 1.06
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
                tapScale = 1.0
            }
        }

        // 表情切换 + 换一句气泡
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
            isHappy.toggle()
            bubbleText = nextBubbleMessage()
            bubbleID = UUID()
        }
    }

    /// 第一次点击优先揭晓断签日记，之后随机/按时间问候
    private func nextBubbleMessage() -> String {
        if let days = pendingAbsenceDays {
            pendingAbsenceDays = nil
            return "第 \(days) 天没见了，我把你离开的日子记在了小本本上……"
        }

        let pool = [
            "摸摸我~",
            "今天也要加油哦！",
            timeGreeting()
        ]
        return pool.randomElement() ?? "今天也要加油哦！"
    }

    private func timeGreeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())

        switch hour {
        case 5..<11:
            return "早上好呀，小跑陪你开始今天～"
        case 11..<14:
            return "中午啦，先吃点东西再学吧～"
        case 14..<18:
            return "下午也要慢慢来，不急～"
        case 18..<23:
            return "晚上好，今天辛苦啦～"
        default:
            return "这么晚还在呀，早点休息哦～"
        }
    }

    // MARK: - 断签日记

    private func prepareDiaryAndRecordOpen() {
        let now = Date()

        if lastOpenDate > 0 {
            let gap = now.timeIntervalSince1970 - lastOpenDate
            if gap > 24 * 60 * 60 {
                pendingAbsenceDays = max(1, Int(gap / (24 * 60 * 60)))
            }
        }

        lastOpenDate = now.timeIntervalSince1970
    }

    // MARK: - 相册

    private func loadPhoto(_ item: PhotosPickerItem) {
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }

            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.3)) {
                    customImage = image
                }
            }
        }
    }

    // MARK: - 呼吸

    private func startBreathing() {
        isBreathing = false
        withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
            isBreathing = true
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

// MARK: - 对话气泡

private struct CozySpeechBubble: View {
    let text: String

    var body: some View {
        VStack(spacing: -1) {
            Text(text)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.themeCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(Color.themeBorder, lineWidth: 2)
                        )
                )
                .shadow(color: Color.themeText.opacity(0.1), radius: 8, y: 4)

            BubbleTail()
                .fill(Color.themeCard)
                .frame(width: 20, height: 11)
                .shadow(color: Color.themeText.opacity(0.06), radius: 2, y: 2)
        }
        .frame(maxWidth: 320)
    }
}

private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - 动森风背景（云朵 + 山丘）

private struct CozyBackground: View {
    @State private var drift = false

    var body: some View {
        // GeometryReader 隔离布局：山丘/云朵只负责画，不把父视图撑宽
        GeometryReader { geometry in
            ZStack {
                // 奶油天空 → 浅草绿
                LinearGradient(
                    colors: [Color(hex: "#FDF7E7"), Color(hex: "#EAF6DC")],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // 云朵（柔和椭圆拼出来的，缓慢左右飘）
                cloud(width: 120, height: 46)
                    .position(x: geometry.size.width * 0.22, y: 132)
                    .offset(x: drift ? 18 : -10)
                    .opacity(0.85)

                cloud(width: 96, height: 38)
                    .position(x: geometry.size.width * 0.85, y: 210)
                    .offset(x: drift ? -14 : 12)
                    .opacity(0.7)

                cloud(width: 70, height: 30)
                    .position(x: geometry.size.width * 0.6, y: 78)
                    .offset(x: drift ? 10 : -8)
                    .opacity(0.6)

                // 山丘
                VStack(spacing: 0) {
                    Spacer()

                    ZStack(alignment: .bottom) {
                        Ellipse()
                            .fill(Color(hex: "#CFE8B8"))
                            .frame(width: geometry.size.width * 1.4, height: 280)
                            .offset(x: -110, y: 130)

                        Ellipse()
                            .fill(Color(hex: "#BCDE9F"))
                            .frame(width: geometry.size.width * 1.25, height: 250)
                            .offset(x: 135, y: 150)
                    }
                    .frame(height: 230)
                }
            }
            .clipped()
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }

    /// 用三个椭圆拼一朵软绵绵的云
    private func cloud(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Ellipse()
                .fill(Color.white.opacity(0.9))
                .frame(width: width, height: height)

            Ellipse()
                .fill(Color.white.opacity(0.9))
                .frame(width: width * 0.55, height: height * 1.25)
                .offset(x: -width * 0.24, y: -height * 0.3)

            Ellipse()
                .fill(Color.white.opacity(0.9))
                .frame(width: width * 0.5, height: height)
                .offset(x: width * 0.28, y: -height * 0.18)
        }
        .frame(width: width, height: height)
    }
}

struct PetView_Previews: PreviewProvider {
    static var previews: some View {
        PetView()
            .environmentObject(AppStore())
    }
}
