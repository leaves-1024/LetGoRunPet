//
//  PetView.swift
//  LetGoRunPet
//
//  伙伴（宠物）页（负责人：Leaves）
//  白膜引擎 + 三部件自定义（身体 / 常态头 / 点击头）+ 应用内气泡
//

import SwiftUI
import UIKit
import AudioToolbox
import PhotosUI

// MARK: - 部件类型

enum PetPart {
    case body
    case headNormal
    case headPressed
}

// MARK: - 默认宠物（纯代码手绘的白团子）

/// 手绘备用形象（官方素材缺失、或只自定义了部分部件时使用）。
struct BlobPlaceholderView: View {
    let part: PetPart

    private let bodyColor = Color(hex: "#F5F1E8")
    private let headColor = Color(hex: "#FFFAF2")
    private let outlineColor = Color(hex: "#E6DECD")
    private let inkColor = Color(hex: "#4B3F36")
    private let blushColor = Color(hex: "#F3C4BF")

    var body: some View {
        switch part {
        case .body:
            bodyPlaceholder
        case .headNormal:
            headPlaceholder(pressed: false)
        case .headPressed:
            headPlaceholder(pressed: true)
        }
    }

    // MARK: 身体：圆滚滚的团子

    private var bodyPlaceholder: some View {
        ZStack {
            // 地面上的软阴影，让团子有立体感
            Ellipse()
                .fill(inkColor.opacity(0.08))
                .frame(width: 180, height: 24)
                .blur(radius: 9)
                .offset(y: 118)

            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [bodyColor, bodyColor.opacity(0.94)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 230, height: 250)
                .overlay(
                    // 左上柔光
                    Ellipse()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 92, height: 58)
                        .blur(radius: 12)
                        .offset(x: -44, y: -72)
                )
                .clipShape(Ellipse())
                .overlay(
                    Ellipse().stroke(outlineColor, lineWidth: 2)
                )
                .shadow(color: inkColor.opacity(0.12), radius: 16, y: 12)
        }
        .frame(width: 230, height: 250)
    }

    // MARK: 头部：普通 / 按下两种表情

    private func headPlaceholder(pressed: Bool) -> some View {
        ZStack {
            Circle()
                .fill(headColor)
                .overlay(
                    Circle().stroke(outlineColor, lineWidth: 2)
                )
                .frame(width: 150, height: 150)
                .shadow(color: inkColor.opacity(0.10), radius: 12, y: 8)

            // 眼睛：常态是两点，按下变成 > <
            if pressed {
                HStack(spacing: 26) {
                    SqueezeEyeShape()
                        .stroke(inkColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 14, height: 11)

                    SqueezeEyeShape()
                        .stroke(inkColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 14, height: 11)
                        .rotationEffect(.degrees(180))
                }
                .offset(y: -8)
            } else {
                HStack(spacing: 36) {
                    Circle()
                        .fill(inkColor)
                        .frame(width: 10, height: 10)

                    Circle()
                        .fill(inkColor)
                        .frame(width: 10, height: 10)
                }
                .offset(y: -8)
            }

            // 腮红
            HStack(spacing: 58) {
                Ellipse()
                    .fill(blushColor.opacity(0.55))
                    .frame(width: 20, height: 12)

                Ellipse()
                    .fill(blushColor.opacity(0.55))
                    .frame(width: 20, height: 12)
            }
            .offset(y: 20)

            // 嘴巴：半圆弧
            SmileShape()
                .stroke(inkColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 26, height: 9)
                .offset(y: 27)
        }
        .frame(width: 150, height: 150)
    }
}

// MARK: - 官方灰模素材（Resources/DefaultPet）

/// 从 App Bundle 的 DefaultPet 目录读取 BUG-Clicker 官方灰模
enum PetDefaultAssets {
    static let body = load("body")
    static let head1 = load("head1")
    static let head2 = load("head2")

    private static func load(_ name: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name,
                                        withExtension: "png",
                                        subdirectory: "DefaultPet") else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }
}

/// 出厂默认形象：官方灰模（身体 / 常态头 / 点击头）
struct DefaultPlaceholderView: View {
    let part: PetPart

    var body: some View {
        switch part {
        case .body:
            if let image = PetDefaultAssets.body {
                official(image)
            } else {
                BlobPlaceholderView(part: .body)
            }
        case .headNormal:
            if let image = PetDefaultAssets.head1 {
                official(image)
            } else {
                BlobPlaceholderView(part: .headNormal)
            }
        case .headPressed:
            if let image = PetDefaultAssets.head2 {
                official(image)
            } else {
                BlobPlaceholderView(part: .headPressed)
            }
        }
    }

    private func official(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
    }
}

/// 官方灰模的整体形象：两层素材共用同一张 800×800 画布，直接叠放即可对齐
struct DefaultPetCharacter: View {
    let pressed: Bool

    var body: some View {
        ZStack {
            DefaultPlaceholderView(part: .body)
            DefaultPlaceholderView(part: pressed ? .headPressed : .headNormal)
        }
        .frame(width: 320, height: 320)
    }
}

// MARK: - 手绘形状

/// 半圆形的笑嘴
struct SmileShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY * 2)
        )
        return path
    }
}

/// 眯眼 ">" 形状（旋转 180° 就是 "<"）
struct SqueezeEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return path
    }
}

// MARK: - 应用内气泡

/// 深色半透明圆角气泡 + 小尾巴 + 白字
struct BubbleView: View {
    let text: String

    var body: some View {
        VStack(spacing: -1) {
            Text(text)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.black.opacity(0.78))
                )

            BubbleTailShape()
                .fill(Color.black.opacity(0.78))
                .frame(width: 16, height: 9)
        }
        .frame(maxWidth: 300)
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }
}

struct BubbleTailShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - 宠物页

struct PetView: View {
    @EnvironmentObject var store: AppStore

    /// 默认形象样式（对比测试用，切换这里即可）
    private enum DefaultPetStyle {
        case minimal    // 极简白团子（当前启用）
        case official   // BUG-Clicker 官方灰模
        case blob       // 手绘白团子
    }

    private let defaultPetStyle: DefaultPetStyle = .minimal

    // MARK: 三部件沙盒路径
    @AppStorage("customBodyPath") private var customBodyPath: String = ""
    @AppStorage("customHeadNormalPath") private var customHeadNormalPath: String = ""
    @AppStorage("customHeadClickPath") private var customHeadClickPath: String = ""

    // MARK: 断签记录
    @AppStorage("lastOpenDate") private var lastOpenDate: Double = 0

    // MARK: 状态
    @State private var isPressed = false
    @State private var bubbleText: String?
    @State private var bubbleID = UUID()
    @State private var pendingAbsenceDays: Int?
    @State private var showCustomize = false

    @State private var bodyImage: UIImage?
    @State private var headNormalImage: UIImage?
    @State private var headClickImage: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            CozyBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // 给右上角「自定义」按钮留位置
                    Spacer(minLength: 56)

                    // 气泡（在宠物上方）
                    bubbleLayer

                    // 宠物展示：身体 + 头部
                    petStage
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

            customizeButton
        }
        .onAppear {
            loadCustomImages()
            prepareAbsenceRecord()
        }
    }

    // MARK: - 气泡层

    private var bubbleLayer: some View {
        ZStack {
            if let bubbleText {
                BubbleView(text: bubbleText)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .frame(height: 62)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 宠物展示（ZStack：身体在底、头部在上）

    private var petStage: some View {
        ZStack {
            if !hasAnyCustomImage {
                // 未选任何相册图片：按 defaultPetStyle 显示默认形象
                defaultPetView
            } else {
                // 底层：身体
                if let bodyImage {
                    Image(uiImage: bodyImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 250, height: 250)
                } else {
                    BlobPlaceholderView(part: .body)
                }

                // 上层：头部
                headView
                    .scaleEffect(1.0)          // ← 头部缩放初始值（微调这里）
                    .offset(y: -50)            // ← 头部位置初始值（微调这里）
            }
        }
        .frame(width: 300, height: 320)
        .contentShape(Rectangle())
    }

    /// 三个部件是否都还没选图
    private var hasAnyCustomImage: Bool {
        bodyImage != nil || headNormalImage != nil || headClickImage != nil
    }

    /// 默认形象（无任何自定义图片时）
    @ViewBuilder
    private var defaultPetView: some View {
        switch defaultPetStyle {
        case .minimal:
            MinimalPetView(isPressed: isPressed)
        case .official:
            DefaultPetCharacter(pressed: isPressed)
        case .blob:
            ZStack {
                BlobPlaceholderView(part: .body)
                BlobPlaceholderView(part: isPressed ? .headPressed : .headNormal)
                    .offset(y: -50)
            }
        }
    }

    @ViewBuilder
    private var headView: some View {
        if isPressed {
            if let headClickImage {
                headImage(headClickImage)
            } else if let headNormalImage {
                // 没配点击头时沿用常态头，避免按下瞬间闪白膜
                headImage(headNormalImage)
            } else {
                BlobPlaceholderView(part: .headPressed)
            }
        } else {
            if let headNormalImage {
                headImage(headNormalImage)
            } else {
                BlobPlaceholderView(part: .headNormal)
            }
        }
    }

    private func headImage(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(width: 150, height: 150)
            .clipShape(Circle())
    }

    // MARK: - 自定义入口

    private var customizeButton: some View {
        Button {
            showCustomize = true
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color.themeText)
                .frame(width: 44, height: 44)
                .background(Color.themeCard)
                .clipShape(Circle())
                .overlay(
                    Circle().stroke(Color.themeBorder, lineWidth: 2)
                )
                .shadow(color: Color.themeText.opacity(0.1), radius: 6, y: 3)
        }
        .accessibilityLabel("自定义宠物")
        .padding(.top, 10)
        .padding(.trailing, 20)
        .sheet(isPresented: $showCustomize) {
            PetCustomizeSheet { image, key in
                saveImageToSandbox(image, key: key)
            }
        }
    }

    // MARK: - 经验值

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

    // MARK: - 点击交互

    private func handlePetTap() {
        // 系统音效 1104
        AudioServicesPlaySystemSound(1104)

        withAnimation(.easeOut(duration: 0.08)) {
            isPressed = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeOut(duration: 0.08)) {
                isPressed = false
            }
            showNextBubble()
        }
    }

    private func showNextBubble() {
        if let days = pendingAbsenceDays {
            pendingAbsenceDays = nil
            presentBubble("第 \(days) 天没见了……")
            return
        }

        presentBubble(randomLine())
    }

    private func presentBubble(_ text: String) {
        let id = UUID()
        bubbleID = id

        withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
            bubbleText = text
        }

        // 3 秒后淡出
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            guard bubbleID == id else { return }
            withAnimation(.easeOut(duration: 0.35)) {
                bubbleText = nil
            }
        }
    }

    private func randomLine() -> String {
        let pool = [
            "摸摸我~",
            "今天也要加油哦！",
            "休息一下也没关系的～",
            "慢慢来，我在呢。",
            timeGreeting()
        ]
        return pool.randomElement() ?? "今天也要加油哦！"
    }

    private func timeGreeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())

        switch hour {
        case 5..<11:
            return "早上好呀，今天也一起努力～"
        case 11..<14:
            return "中午啦，先吃点东西吧～"
        case 14..<18:
            return "下午慢慢来，不急～"
        case 18..<23:
            return "晚上好，今天辛苦啦～"
        default:
            return "这么晚还在呀，早点休息哦～"
        }
    }

    // MARK: - 断签

    private func prepareAbsenceRecord() {
        let now = Date().timeIntervalSince1970

        if lastOpenDate > 0 {
            let gap = now - lastOpenDate
            if gap > 24 * 60 * 60 {
                pendingAbsenceDays = max(1, Int(gap / (24 * 60 * 60)))
            }
        }

        lastOpenDate = now
    }

    // MARK: - 沙盒存图 / 读图

    private func loadCustomImages() {
        bodyImage = loadImage(at: customBodyPath)
        headNormalImage = loadImage(at: customHeadNormalPath)
        headClickImage = loadImage(at: customHeadClickPath)
    }

    private func loadImage(at path: String) -> UIImage? {
        guard !path.isEmpty,
              FileManager.default.fileExists(atPath: path) else { return nil }
        return UIImage(contentsOfFile: path)
    }

    /// 把相册图片写入沙盒，并把路径写进对应的 @AppStorage
    private func saveImageToSandbox(_ image: UIImage, key: String) {
        guard let data = image.jpegData(compressionQuality: 0.9) else { return }

        let fileManager = FileManager.default
        let directory = fileManager
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PetCustom", isDirectory: true)

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            let url = directory.appendingPathComponent("\(key).jpg")
            try data.write(to: url, options: .atomic)

            switch key {
            case "customBodyPath":
                customBodyPath = url.path
            case "customHeadNormalPath":
                customHeadNormalPath = url.path
            case "customHeadClickPath":
                customHeadClickPath = url.path
            default:
                break
            }

            loadCustomImages()
        } catch {
            // 写入失败时保持原配置不变
        }
    }
}

// MARK: - 自定义面板（Sheet）

struct PetCustomizeSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// (选中图片, 目标 key)
    let onSave: (UIImage, String) -> Void

    @State private var bodyItem: PhotosPickerItem?
    @State private var headNormalItem: PhotosPickerItem?
    @State private var headClickItem: PhotosPickerItem?

    @State private var showBodyPicker = false
    @State private var showHeadNormalPicker = false
    @State private var showHeadClickPicker = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                VStack(spacing: 14) {
                    customizeRow(title: "修改身体",
                                 subtitle: "整只宠物的底部",
                                 icon: "figure.stand") {
                        showBodyPicker = true
                    }

                    customizeRow(title: "修改常态头",
                                 subtitle: "平时显示的头部",
                                 icon: "face.smiling") {
                        showHeadNormalPicker = true
                    }

                    customizeRow(title: "修改点击头",
                                 subtitle: "按住时替换的头部",
                                 icon: "hand.tap") {
                        showHeadClickPicker = true
                    }

                    Spacer()
                }
                .padding(20)
            }
            .navigationTitle("自定义宠物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
        }
        .photosPicker(isPresented: $showBodyPicker,
                      selection: $bodyItem,
                      matching: .images)
        .photosPicker(isPresented: $showHeadNormalPicker,
                      selection: $headNormalItem,
                      matching: .images)
        .photosPicker(isPresented: $showHeadClickPicker,
                      selection: $headClickItem,
                      matching: .images)
        .onChange(of: bodyItem) { newItem in
            handle(newItem, key: "customBodyPath")
        }
        .onChange(of: headNormalItem) { newItem in
            handle(newItem, key: "customHeadNormalPath")
        }
        .onChange(of: headClickItem) { newItem in
            handle(newItem, key: "customHeadClickPath")
        }
    }

    private func customizeRow(title: String,
                              subtitle: String,
                              icon: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Color.themeGreen)
                    .frame(width: 44, height: 44)
                    .background(Color.themeBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(.body, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText)

                    Text(subtitle)
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.6))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color.themeBorder)
            }
            .padding(14)
            .background(Color.themeCard)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.themeBorder, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private func handle(_ item: PhotosPickerItem?, key: String) {
        guard let item else { return }

        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                await MainActor.run {
                    onSave(image, key)
                }
            }
        }
    }
}

// MARK: - 动森风背景（云朵 + 山丘）

private struct CozyBackground: View {
    @State private var drift = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(
                    colors: [Color(hex: "#FDF7E7"), Color(hex: "#EAF6DC")],
                    startPoint: .top,
                    endPoint: .bottom
                )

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

// MARK: - Preview

struct PetView_Previews: PreviewProvider {
    static var previews: some View {
        PetView()
            .environmentObject(AppStore())
    }
}
