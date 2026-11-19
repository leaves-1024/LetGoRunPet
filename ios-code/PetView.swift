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
                Color.clear
            }
        case .headNormal:
            if let image = PetDefaultAssets.head1 {
                official(image)
            } else {
                Color.clear
            }
        case .headPressed:
            if let image = PetDefaultAssets.head2 {
                official(image)
            } else {
                Color.clear
            }
        }
    }

    private func official(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
    }
}

/// 官方灰模的整体形象：两层素材共用同一张 800×800 画布，直接叠放即可对齐。
/// 常态头一直铺在底层，点击头常驻上层只动透明度，避免图片销毁重建导致闪烁。
struct DefaultPetCharacter: View {
    let pressed: Bool
    /// 松手回弹的额外位移（正数下移）
    var dip: CGFloat = 0

    var body: some View {
        ZStack {
            DefaultPlaceholderView(part: .body)

            // 底层：常态头
            DefaultPlaceholderView(part: .headNormal)

            // 上层：点击头，只改透明度
            DefaultPlaceholderView(part: .headPressed)
                .opacity(pressed ? 1 : 0)
        }
        .frame(width: 320, height: 320)
        .offset(y: dip)
        .animation(.easeInOut(duration: 0.10), value: pressed)
        .drawingGroup()
    }
}

// MARK: - 橘猫素材（Assets.xcassets）

/// 三张 500×500 素材拼合的橘猫。
/// AI 素材在画布里不一定完全对齐，微调下面「调参区」即可。
struct CatPetCharacter: View {
    let pressed: Bool
    /// 松手回弹的额外位移（正数下移）
    var dip: CGFloat = 0

    // ===== 调参区（改这里）=====

    /// 每张图渲染的边长（500×500 画布等比缩放）
    private let canvasSize: CGFloat = 230

    /// 身体：缩放 + 位移
    private let bodyScale: CGFloat = 1.0
    private let bodyOffset = CGSize(width: 0, height: 55)

    /// 头部：缩放 + 位移（主要微调这两项）
    private let headScale: CGFloat = 1.0
    private let headOffset = CGSize(width: 0, height: -81)

    // ==========================

    var body: some View {
        ZStack {
            Image("pet_cat_body")
                .resizable()
                .scaledToFit()
                .frame(width: canvasSize, height: canvasSize)
                .scaleEffect(bodyScale)
                .offset(bodyOffset)

            // 头部的两张图常驻，只切透明度：
            // 底层常态头一直亮着，上层点击头 0→1 淡入，不会有销毁重建的空档
            headImage("pet_cat_head_normal")
                .opacity(1)

            headImage("pet_cat_head_click")
                .opacity(pressed ? 1 : 0)
        }
        .frame(width: 300, height: 340)
        .offset(y: dip)
        .animation(.easeInOut(duration: 0.10), value: pressed)
        .drawingGroup()
    }

    private func headImage(_ name: String) -> some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .frame(width: canvasSize, height: canvasSize)
            .scaleEffect(headScale)
            .offset(headOffset)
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

    /// 默认皮肤：cat = 橘猫素材，official = BUG-Clicker 灰模
    @AppStorage("selectedDefaultSkin") private var selectedSkin: String = "cat"

    // MARK: 三部件沙盒路径
    @AppStorage("customBodyPath") private var customBodyPath: String = ""
    @AppStorage("customHeadNormalPath") private var customHeadNormalPath: String = ""
    @AppStorage("customHeadClickPath") private var customHeadClickPath: String = ""

    // MARK: 断签记录
    @AppStorage("lastOpenDate") private var lastOpenDate: Double = 0

    // MARK: 状态
    @State private var isPressed = false
    /// 手指是否正按在宠物上（DragGesture 的按压态，抬起/被打断时自动复位）
    @GestureState private var isPressing = false
    /// 连点/回弹时作废上一轮延时任务用
    @State private var pressToken = 0
    /// 松手回弹的头部位移（0 = 原位）
    @State private var headDip: CGFloat = 0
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
                        .simultaneousGesture(petPressGesture)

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

            topButtons
        }
        .onAppear {
            loadCustomImages()
            prepareAbsenceRecord()
        }
        .onChange(of: isPressing) { pressing in
            if pressing {
                handlePressDown()
            } else {
                handlePressUp()
            }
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

    /// 所有图层都常驻，只改透明度做切换，避免销毁重建导致的白屏/撕裂：
    /// - 内置皮肤：橘猫 / 灰模两层叠放，淡入淡出
    /// - 自定义部件：相册选了图才淡入，没选就淡出
    private var petStage: some View {
        ZStack {
            defaultPetView
                .opacity(hasAnyCustomImage ? 0 : 1)

            customPetView
                .opacity(hasAnyCustomImage ? 1 : 0)
                .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.20), value: selectedSkin)
        .animation(.easeInOut(duration: 0.20), value: hasAnyCustomImage)
        .frame(width: 300, height: 320)
        .contentShape(Rectangle())
    }

    /// 三个部件是否至少选了一张图
    private var hasAnyCustomImage: Bool {
        bodyImage != nil || headNormalImage != nil || headClickImage != nil
    }

    /// 内置皮肤：两套形象常驻叠放，靠透明度切换（不再用 if/else 拆视图）。
    /// 两层都用 easeOut 淡入淡出：开头变化快、结尾慢，两层重叠期更“实”，
    /// 中间几乎不会透出背景色（线性曲线会在中点发白）。
    private var defaultPetView: some View {
        ZStack {
            DefaultPetCharacter(pressed: isPressed, dip: headDip)
                .opacity(selectedSkin == "cat" ? 0 : 1)
                .animation(.easeOut(duration: 0.20), value: selectedSkin)

            CatPetCharacter(pressed: isPressed, dip: headDip)
                .opacity(selectedSkin == "cat" ? 1 : 0)
                .animation(.easeOut(duration: 0.20), value: selectedSkin)
        }
    }

    /// 自定义部件：身体 + 双层头部（常态在底、点击头在上，只切透明度）
    private var customPetView: some View {
        ZStack {
            if let bodyImage {
                Image(uiImage: bodyImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 250, height: 250)
            } else {
                DefaultPlaceholderView(part: .body)
                    .frame(width: 230, height: 250)
            }

            ZStack {
                if let headNormalImage {
                    headImage(headNormalImage)
                } else {
                    DefaultPlaceholderView(part: .headNormal)
                        .frame(width: 150, height: 150)
                }

                // 没配点击头时沿用常态头，按下不会闪白膜
                if let clickImage = headClickImage ?? headNormalImage {
                    headImage(clickImage)
                        .opacity(isPressed ? 1 : 0)
                }
            }
            .scaleEffect(1.0)              // ← 头部缩放初始值（微调这里）
            .offset(y: -50 + headDip)      // ← 头部位置初始值（微调这里）
            .animation(.easeInOut(duration: 0.10), value: isPressed)
        }
    }

    private func headImage(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(width: 150, height: 150)
            .clipShape(Circle())
    }

    // MARK: - 顶部按钮

    private var topButtons: some View {
        HStack(spacing: 10) {
            skinButton
            customizeButton
        }
        .padding(.top, 10)
        .padding(.trailing, 20)
    }

    /// 循环切换默认皮肤：cat → official → cat
    /// 动画交给 petStage 上的 .animation(value: selectedSkin)，这里直接改状态即可
    private var skinButton: some View {
        Button {
            selectedSkin = (selectedSkin == "cat") ? "official" : "cat"
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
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
        .accessibilityLabel("切换默认皮肤")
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

    // MARK: - 按压交互（按住保持点击头，松手弹性回弹）

    /// 用 DragGesture(minimumDistance: 0) 区分「按下」和「松开」；
    /// @GestureState 在抬手/手势被打断时自动复位，不必自己兜底。
    /// 用 simultaneousGesture 是为了不抢掉 ScrollView 的滚动。
    private var petPressGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isPressing) { _, state, _ in
                state = true
            }
    }

    /// 手指按下：点击头淡入 + 播系统音效
    private func handlePressDown() {
        // 作废还没弹完的回弹任务，避免连点时被上一轮打断
        pressToken &+= 1

        // 系统音效 1104
        AudioServicesPlaySystemSound(1104)

        withAnimation(.easeOut(duration: 0.08)) {
            isPressed = true
        }
    }

    /// 手指松开：点击头淡回常态头；头部先向下沉一点做「惯性」，再用 spring 弹回。
    private func handlePressUp() {
        let token = pressToken

        showNextBubble()

        // 变脸：两层图常驻，只走透明度，0.1s 交叉淡出，不存在重建空档
        withAnimation(.easeInOut(duration: 0.10)) {
            isPressed = false
        }

        // 回弹：先下沉，再由弹簧送回原位（spring 自带的过冲就是那下「弹」）
        withAnimation(.easeOut(duration: 0.08)) {
            headDip = 9
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            guard token == pressToken else { return }
            withAnimation(.interpolatingSpring(stiffness: 240, damping: 12)) {
                headDip = 0
            }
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
