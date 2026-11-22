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

// MARK: - 应用内气泡

/// 白色圆角气泡 + 小尾巴 + 主文字色，和「我的」页的卡片同一套质感
struct BubbleView: View {
    let text: String

    var body: some View {
        VStack(spacing: -1) {
            Text(text)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.themeSurface)
                )

            BubbleTailShape()
                .fill(Color.themeSurface)
                .frame(width: 16, height: 9)
        }
        .frame(maxWidth: 300)
        .shadow(color: Color.themeShadow, radius: 10, x: 0, y: 4)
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
    @ObservedObject private var energy = EnergyStore.shared

    /// 当前皮肤 id（新键）
    @AppStorage("selectedSkinID") private var selectedSkinID: String = ""
    /// 旧键：只读，用于把老用户的选择迁移过来（cat / official）
    @AppStorage("selectedDefaultSkin") private var selectedSkin: String = "cat"

    /// 自定义图片功能开关（实验分支：已打开）
    private let customSkinEnabled = true

    // MARK: 自定义部件几何
    /// 与默认皮肤（橘猫）同尺寸，切内置 / 自定义时大小位置不跳
    private let customCanvas: CGFloat = 230
    private let customBodyOffsetY: CGFloat = 55
    private let customHeadOffsetY: CGFloat = -81
    private let customHitSize: CGFloat = 210

    // MARK: 三部件沙盒路径
    @AppStorage("customBodyPath") private var customBodyPath: String = ""
    @AppStorage("customHeadNormalPath") private var customHeadNormalPath: String = ""
    @AppStorage("customHeadClickPath") private var customHeadClickPath: String = ""

    // MARK: 断签记录
    @AppStorage("lastOpenDate") private var lastOpenDate: Double = 0

    // MARK: 状态
    /// 头部变脸（只在头被按下时为 true）
    @State private var isPressed = false
    /// 头部当前是否有手指按着（防止 onChanged 重复触发）
    @State private var isHeadDown = false
    /// 连点/回弹时作废上一轮延时任务用
    @State private var pressToken = 0
    /// 自定义图片入场缩放（0.9 → 1.0）
    @State private var customScale: CGFloat = 1.0
    @State private var bubbleText: String?
    @State private var bubbleID = UUID()
    @State private var pendingAbsenceDays: Int?
    @State private var showCustomize = false
    @State private var showSkinPicker = false
    @State private var showGrowthLog = false
    /// 改名弹窗
    @State private var showRename = false
    @State private var nameDraft = ""

    /// 当前皮肤的三张图（只常驻一套，切换时由 SkinCatalog 释放旧的）
    @State private var skinAssets: SkinAssets?
    /// 切皮肤时的入场缩放
    @State private var skinScale: CGFloat = 1.0

    /// 开心表情的截止时间（连点 / 刚完成目标）
    @State private var happyUntil: Date?
    /// 是否正处在"被摸头"状态
    @State private var isPetted = false
    /// 状态台词每次启动只说一遍
    @State private var hasSpokenEnergyLine = false
    /// 上次看到的等级，用来判断「刚升级」
    @AppStorage("pet.lastSeenLevel") private var lastSeenLevel: Int = 1
    /// 本次启动是否攒了一句「刚刚升级」
    @State private var pendingLevelUp = false
    /// 连点计数（判断 3 连击）
    @State private var bodyTapCount = 0
    @State private var lastBodyTapAt: Date = .distantPast
    /// 上一次的账本条数，用来感知"刚获得经验"
    @State private var lastLedgerCount = 0
    /// 上一条说过的台词，避免连续重复
    @State private var lastSpokenLine: String?
    /// 上一次出过问候的时段（0-4 深夜 / 5-10 早 / 11-13 午 / 14-17 下午 / 18-22 晚）
    @State private var lastGreetingBucket: Int?

    // MARK: 摸头手势（摩擦为主、长按兜底）
    /// 本次按压累计的横向路程
    @State private var rubDistance: CGFloat = 0
    /// 方向反转次数
    @State private var rubReversals = 0
    /// 上一次的横向位移
    @State private var lastRubX: CGFloat = 0
    /// 当前摩擦方向：+1 右、-1 左、0 未定
    @State private var rubDirection: CGFloat = 0
    /// 长按兜底任务
    @State private var longPressTask: DispatchWorkItem?

    @State private var bodyImage: UIImage?
    @State private var headNormalImage: UIImage?
    @State private var headClickImage: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            CozyBackground()
            energyAmbient

            ScrollView(showsIndicators: false) {
                pageContent
            }

            topButtons
        }
        .onAppear {
            if customSkinEnabled { loadCustomImages() }
            syncSkinAssets()
            prepareAbsenceRecord()
            lastLedgerCount = store.exp.database.ledger.count

            // 等级比上次看到的高，就攒一句「升级了」，下次点它时说
            if store.pet.level > lastSeenLevel {
                pendingLevelUp = true
            }
            lastSeenLevel = store.pet.level

            // 活力是懒加载的：把离开这段时间的自然回归补上
            energy.settleIfNeeded()
            // 状态台词每次启动只说一次，来回切 Tab 不再重复
            if !hasSpokenEnergyLine {
                hasSpokenEnergyLine = true
                let line = PetLines.energy(tier: energy.tier, excluding: lastSpokenLine)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    if bubbleText == nil { presentBubble(line) }
                }
            }

            #if DEBUG
            // 截图用：`-openCustomize` 直接把自定义面板打开，方便 CI 拍到这个 Sheet
            if ProcessInfo.processInfo.arguments.contains("-openCustomize") {
                showCustomize = true
            }
            PageSnapshot.exportIfRequested(
                ZStack {
                    CozyBackground()
                    pageContent
                }
                .environmentObject(store)
            )
            #endif
        }
        .onChange(of: selectedSkinID) { _ in
            syncSkinAssets()
        }
        .onChange(of: store.exp.database.ledger.count) { newCount in
            // 刚拿到经验（专注结算 / 完成目标 / 复习）→ 开心，并说一句对应的话
            if newCount > lastLedgerCount, let last = store.exp.database.ledger.last {
                triggerHappy()
                switch last.source {
                case .goal, .task:
                    presentBubble(PetLines.goalDone(excluding: lastSpokenLine))
                case .review:
                    presentBubble(PetLines.reviewDone(excluding: lastSpokenLine))
                case .focus:
                    presentBubble(PetLines.focusFinished(minutes: self.focusMinutes(forKey: last.key),
                                                         excluding: lastSpokenLine))
                }
            }
            lastLedgerCount = newCount
        }
        .onChange(of: hasAnyCustomImage) { hasCustom in
            guard hasCustom else { return }
            // 自定义图片入场：先缩到 0.9，再用弹簧“啵”地回到 1.0
            customScale = 0.9
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.62)) {
                    customScale = 1.0
                }
            }
        }
        .alert("给伙伴改个名字", isPresented: $showRename) {
            TextField("名字", text: $nameDraft)
            Button("保存") {
                store.renamePet(nameDraft)
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("名字留空不会生效。")
        }
    }

    // MARK: - 页面内容（ScrollView 与整页导出共用）

    private var pageContent: some View {
        VStack(spacing: 16) {
            // 给右上角工具按钮留位置
            Spacer(minLength: 56)

            // 气泡（在宠物上方）
            bubbleLayer

            // 宠物展示：身体 + 头部
            petStage

            // 名字 + 等级（名字旁边的铅笔可以改名）
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text(store.pet.name)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)

                    Button {
                        nameDraft = store.pet.name
                        showRename = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color.themeGreen)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.themeSurface))
                            .shadow(color: Color.themeShadow, radius: 6, x: 0, y: 2)
                            // 视觉仍是 28，热区补到 44：外扩 8 再收回 8，布局不变
                            .padding(8)
                            .contentShape(Rectangle())
                            .padding(-8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("给伙伴改名")
                }

                Text("Lv.\(store.pet.level)")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeCard)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.themeGreen)
                    .cornerRadius(14)
            }

            expCard

            Spacer(minLength: 24)
        }
        .padding(.horizontal, 20)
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

    // MARK: - 宠物展示（身体在底、头部在上；头/身交互区各自独立）

    /// 视觉层与交互层分离：
    /// - 皮肤切换：旧皮肤瞬隐（靠 .id 重建），新皮肤从 0.9 弹簧放大（不做交叉淡变，不叠影）
    /// - 头 / 身：命中区各自绑定手势，点头只变脸，点身体只弹跳
    private var petStage: some View {
        ZStack {
            ZStack {
                // 传了自定义图就整只替换；否则统一走 SkinCharacter + SkinDefinition
                if hasAnyCustomImage {
                    customPetView
                        .scaleEffect(customScale)
                } else if let skinAssets {
                    SkinCharacter(
                        skin: currentSkin,
                        assets: skinAssets,
                        expression: currentExpression,
                        onHeadDragChange: handleHeadDragChange,
                        onHeadDragEnd: handleHeadDragEnd,
                        onBody: handleBodyTap
                    )
                    .id(currentSkin.id)
                    .scaleEffect(skinScale)
                }
            }

            // 困倦时头顶冒 Zzz
            if energy.tier == .sleepy {
                HStack(spacing: 3) {
                    Text("Z").font(.system(size: 13, weight: .bold, design: .rounded))
                    Text("z").font(.system(size: 17, weight: .bold, design: .rounded))
                    Text("z").font(.system(size: 22, weight: .bold, design: .rounded))
                }
                .foregroundColor(Color.themeText.opacity(0.55))
                .offset(x: 92, y: -118)
                .allowsHitTesting(false)
                .accessibilityLabel("有点困")
            }
        }
        .frame(width: 300, height: 320)
    }

    /// 活力带来的环境氛围：高时暖光，低时略暗，中间不加任何东西
    @ViewBuilder
    private var energyAmbient: some View {
        switch energy.tier {
        case .energized:
            RadialGradient(colors: [Color.themeYellow.opacity(0.30), .clear],
                           center: .center,
                           startRadius: 10,
                           endRadius: 360)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        case .sleepy:
            Color.black.opacity(0.10)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        case .steady:
            EmptyView()
        }
    }

    /// key 形如 "focus:<uuid>"，用来回查那场专注的分钟数
    private func focusMinutes(forKey key: String) -> Int {
        let parts = key.split(separator: ":")
        guard parts.count == 2, let uuid = UUID(uuidString: String(parts[1])) else { return 0 }
        return store.exp.database.sessions.first { $0.id == uuid }?.realMinutes ?? 0
    }

    /// 当前表情：按优先级抢占，同一时刻只有一个
    private var currentExpression: PetExpression {
        if isPetted { return .petted }
        if isPressed { return .pressed }
        if let happyUntil, happyUntil > Date() { return .happy }
        if pendingAbsenceDays != nil { return .sad }
        if isSleepyNow { return .sleepy }
        return .idle
    }

    /// 困倦：今天还没专注，且已经到 23 点之后
    private var isSleepyNow: Bool {
        store.exp.todayRealMinutes == 0 && Calendar.current.component(.hour, from: Date()) >= 23
    }

    /// 当前皮肤（缺素材时回落到出厂默认）
    private var currentSkin: SkinDefinition {
        SkinCatalog.shared.definition(id: resolvedSkinID) ?? SkinCatalog.shared.defaultDefinition
    }

    /// 新键优先；没有就沿用旧键（cat / official），保证老用户的选择不被重置
    private var resolvedSkinID: String {
        if !selectedSkinID.isEmpty { return selectedSkinID }
        return selectedSkin.isEmpty ? SkinCatalog.defaultID : selectedSkin
    }

    /// 同步当前皮肤的图片：装了就加载，没装就回落到默认皮肤并提示一次
    private func syncSkinAssets() {
        let catalog = SkinCatalog.shared
        let skin = currentSkin

        if catalog.isInstalled(skin), let assets = catalog.assets(for: skin) {
            skinAssets = assets
            if selectedSkinID != skin.id { selectedSkinID = skin.id }
        } else {
            let fallback = catalog.defaultDefinition
            skinAssets = catalog.assets(for: fallback)
            // 不要寫回 selectedSkinID：素材可能只是這次建置漏帶，
            // 靜默把使用者的選擇改成預設，之後就再也回不去了。
        }

        // 入场：0.9 → 1.0 弹簧
        skinScale = 0.9
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                skinScale = 1.0
            }
        }
    }

    /// 三个部件是否至少选了一张图（功能关闭时恒为 false，整套自定义分支不参与布局）
    private var hasAnyCustomImage: Bool {
        customSkinEnabled && (bodyImage != nil || headNormalImage != nil || headClickImage != nil)
    }

    /// 自定义部件：身体 + 双层头部，头 / 身命中区同样独立
    private var customPetView: some View {
        ZStack {
            // 视觉层
            ZStack {
                if let bodyImage {
                    Image(uiImage: bodyImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: customCanvas, height: customCanvas)
                        .offset(y: customBodyOffsetY)
                } else {
                    DefaultPlaceholderView(part: .body)
                        .frame(width: customCanvas, height: customCanvas)
                        .offset(y: customBodyOffsetY)
                }

                ZStack {
                    if let headNormalImage {
                        headImage(headNormalImage)
                    } else {
                        DefaultPlaceholderView(part: .headNormal)
                            .frame(width: customCanvas, height: customCanvas)
                    }

                    // 没配点击头时沿用常态头，按下不会闪白膜
                    if let clickImage = headClickImage ?? headNormalImage {
                        headImage(clickImage)
                            .opacity(isPressed ? 1 : 0)
                            .animation(.easeInOut(duration: 0.1), value: isPressed)
                    }
                }
                .offset(y: customHeadOffsetY)
            }
            .allowsHitTesting(false)

            // 交互层：身体铺底，头部圆形盖在上面
            Color.clear
                .contentShape(Rectangle())
                .gesture(TapGesture().onEnded { handleBodyTap() })

            Color.clear
                .frame(width: customHitSize, height: customHitSize)
                .contentShape(Circle())
                .offset(y: customHeadOffsetY)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in handleHeadDown() }
                        .onEnded { _ in handleHeadUp() }
                )
        }
    }

    private func headImage(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(width: customCanvas, height: customCanvas)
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

    /// 右上角圆形工具按钮：尺寸、底色、阴影只写一次；不描边，和「我的」页同一套质感
    private func roundButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color.themeGreen)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.themeSurface))
                .shadow(color: Color.themeShadow, radius: 8, x: 0, y: 2)
        }
    }

    /// 打开皮肤选择器（4 套内置皮肤，缺素材的显示为「未安装」）
    private var skinButton: some View {
        roundButton("paintpalette.fill") { showSkinPicker = true }
            .accessibilityLabel("选择皮肤")
            .sheet(isPresented: $showSkinPicker) {
                SkinPickerView(selectedID: $selectedSkinID)
            }
    }

    // MARK: - 自定义入口

    @ViewBuilder
    private var customizeButton: some View {
        if customSkinEnabled {
            roundButton("slider.horizontal.3") { showCustomize = true }
                .accessibilityLabel("自定义宠物")
                .sheet(isPresented: $showCustomize) {
                    PetCustomizeSheet(onSave: { image, key in
                        saveImageToSandbox(image, key: key)
                    }, onReset: {
                        resetCustomImages()
                    })
                }
        }
    }

    // MARK: - 经验值

    private var expCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                // 光有「0 / 40」看不出是什么，补上单位（和我的一页的 exp 口径一致）
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.themeGreen)

                Text("\(store.pet.exp) / \(store.pet.maxExp) exp")
                    .font(.system(.footnote, design: .rounded).weight(.medium))
                    .monospacedDigit()
                    .foregroundColor(Color.themeTextSecondary)

                Spacer()
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.themeExpTrack)

                    Capsule()
                        .fill(Color.themeGreen)
                        .frame(width: expProgress * geometry.size.width)
                }
            }
            .frame(height: 8)
            .animation(.easeInOut(duration: 0.5), value: store.pet.exp)

            // 成长日志入口：经验从哪来的，点开就能看
            Button {
                showGrowthLog = true
            } label: {
                HStack(spacing: 4) {
                    Text("成长日志")
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundColor(Color.themeGreen)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showGrowthLog) {
                GrowthLogView()
            }
        }
        .softCard(padding: 18, cornerRadius: 22)
    }

    private var expProgress: CGFloat {
        guard store.pet.maxExp > 0 else { return 0 }
        return CGFloat(min(1, max(0, Double(store.pet.exp) / Double(store.pet.maxExp))))
    }

    // MARK: - 头部交互（只变脸，不碰身体弹跳）

    /// 头部按下：点击头淡入 + 播系统音效
    // MARK: - 摸头手势（摩擦为主、长按兜底）

    /// 手指在头上移动：优先判摩擦，判定成立就进入摸头
    private func handleHeadDragChange(_ translation: CGSize) {
        handleHeadDown()

        // 纵向为主 → 视为滚动意图，放弃本次摩擦
        if abs(translation.height) > 40 && abs(translation.width) < 20 {
            rubDistance = 0
            rubReversals = 0
            return
        }

        let delta = translation.width - lastRubX
        lastRubX = translation.width
        guard abs(delta) > 2 else { return }

        let direction: CGFloat = delta > 0 ? 1 : -1
        if rubDirection != 0 && direction != rubDirection {
            rubReversals += 1
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        rubDirection = direction
        rubDistance += abs(delta)

        if !isPetted, rubDistance >= 60, rubReversals >= 2 {
            enterPetted()
        }
    }

    private func handleHeadDragEnd(_ translation: CGSize) {
        longPressTask?.cancel()
        longPressTask = nil

        if isPetted {
            // 松手后保持 0.5 秒再回到常态
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isPetted = false
                }
            }
        }

        // 普通点按：松手时出气泡（摸头的气泡已经在 enterPetted 里出过，不覆盖）
        if !isPetted {
            showNextBubble()
        }

        isHeadDown = false
        withAnimation(.easeInOut(duration: 0.1)) {
            isPressed = false
        }
    }

    /// 进入摸头：换表情 + 气泡 + 轻震动
    private func enterPetted() {
        guard !isPetted else { return }
        isPetted = true
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        // 每天第一次点宠物会回一点活力
        energy.applyPetTap()
        presentBubble(PetLines.petted(excluding: lastSpokenLine))
    }

    private func handleHeadDown() {
        guard !isHeadDown else { return }
        isHeadDown = true

        // 作废还没弹完的回弹任务，避免连点被上一轮打断
        pressToken &+= 1

        // 系统音效 1104
        AudioServicesPlaySystemSound(1104)

        withAnimation(.easeInOut(duration: 0.1)) {
            isPressed = true
        }

        // 重置本次摩擦
        rubDistance = 0
        rubReversals = 0
        lastRubX = 0
        rubDirection = 0

        // 长按兜底：按住 1.5 秒没怎么动也算摸头
        longPressTask?.cancel()
        let task = DispatchWorkItem {
            guard isHeadDown, !isPetted else { return }
            enterPetted()
        }
        longPressTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: task)
    }

    /// 头部松开：气泡立刻出，点击头在 0.1s 后恢复常态头。
    /// 注意：这里不做任何位移/下沉，头部位置保持不动，只有表情在变。
    private func handleHeadUp() {
        guard isHeadDown else { return }
        isHeadDown = false

        let token = pressToken
        showNextBubble()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            guard token == pressToken else { return }
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed = false
            }
        }
    }

    // MARK: - 身体交互（只弹跳，不碰头部变脸）

    private func handleBodyTap() {
        // 3 连击（每次间隔 < 0.9s）→ 开心表情 1.2 秒
        let now = Date()
        if now.timeIntervalSince(lastBodyTapAt) < 0.9 {
            bodyTapCount += 1
        } else {
            bodyTapCount = 1
        }
        lastBodyTapAt = now

        if bodyTapCount >= 3 {
            bodyTapCount = 0
            triggerHappy()
        }

        speakGreetingOrDaily()
    }

    /// 开心表情 1.2 秒
    private func triggerHappy() {
        withAnimation(.easeOut(duration: 0.15)) {
            happyUntil = Date().addingTimeInterval(1.2)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) {
            if let until = happyUntil, until <= Date() { happyUntil = nil }
        }
    }

    private func showNextBubble() {
        if let days = pendingAbsenceDays {
            pendingAbsenceDays = nil
            presentBubble(PetLines.reunion(days: days))
            return
        }

        presentBubble(PetLines.daily(excluding: lastSpokenLine))
    }

    /// 点身体时优先给「时段问候」，同一时段内再次点则转成日常随机，避免复读
    private func speakGreetingOrDaily() {
        let hour = Calendar.current.component(.hour, from: Date())
        let bucket = weekdayBucket(for: hour)

        if bucket != lastGreetingBucket || lastSpokenLine == nil {
            lastGreetingBucket = bucket
            let line = memoryLine()
                ?? (hour >= 23 || hour < 5
                    ? PetLines.lateNight(excluding: lastSpokenLine)
                    : PetLines.greeting(hour: hour))
            presentBubble(line)
        } else {
            presentBubble(PetLines.daily(excluding: lastSpokenLine))
        }
    }

    /// 宠物记得你最近做了什么：有具体记忆就说记忆，没有就用时段问候
    private func memoryLine() -> String? {
        // 刚升级先说，而且只说一次
        if pendingLevelUp {
            pendingLevelUp = false
            return PetLines.justLeveledUp(excluding: lastSpokenLine)
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else {
            return nil
        }

        let todayMinutes = store.focusMinutes(on: today)
        let yesterdayMinutes = store.focusMinutes(on: yesterday)

        // 今天还没开始：最需要被接住的一刻
        if todayMinutes == 0, yesterdayMinutes == 0 {
            return PetLines.dayStart(excluding: lastSpokenLine)
        }
        // 昨天很长
        if todayMinutes == 0, yesterdayMinutes >= 90 {
            return PetLines.yesterdayLong(excluding: lastSpokenLine)
        }
        // 昨天几乎没动
        if yesterdayMinutes > 0, yesterdayMinutes < 10 {
            return PetLines.yesterdayQuiet(excluding: lastSpokenLine)
        }
        // 这一周基本每天都在
        if activeDaysThisWeek() >= 5 {
            return PetLines.weekStreak(excluding: lastSpokenLine)
        }
        // 等级已经很高
        if store.pet.level >= 10 {
            return PetLines.highLevel(excluding: lastSpokenLine)
        }
        return nil
    }

    /// 本周有专注记录的天数（只数到今天）
    private func activeDaysThisWeek() -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<7).reduce(0) { count, offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  day <= today else { return count }
            return count + (store.focusMinutes(on: day) > 0 ? 1 : 0)
        }
    }

    /// 把 24 小时切成 5 段，用来判断"是否需要换一句问候"
    private func weekdayBucket(for hour: Int) -> Int {
        switch hour {
        case 5..<11: return 1
        case 11..<14: return 2
        case 14..<18: return 3
        case 18..<23: return 4
        default: return 0
        }
    }

    private func presentBubble(_ text: String) {
        lastSpokenLine = text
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

    /// 清空三张自定义图：删文件 + 清路径，画面回落到内置皮肤
    private func resetCustomImages() {
        let fileManager = FileManager.default
        for path in [customBodyPath, customHeadNormalPath, customHeadClickPath] where !path.isEmpty {
            try? fileManager.removeItem(atPath: path)
        }

        customBodyPath = ""
        customHeadNormalPath = ""
        customHeadClickPath = ""

        bodyImage = nil
        headNormalImage = nil
        headClickImage = nil
    }
}

// MARK: - 自定义面板（Sheet）

struct PetCustomizeSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// (选中图片, 目标 key)
    let onSave: (UIImage, String) -> Void
    /// 清空已上传的三张图
    let onReset: () -> Void

    @State private var bodyItem: PhotosPickerItem?
    @State private var headNormalItem: PhotosPickerItem?
    @State private var headClickItem: PhotosPickerItem?

    @State private var showBodyPicker = false
    @State private var showHeadNormalPicker = false
    @State private var showHeadClickPicker = false
    @State private var showResetConfirm = false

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

                    Button {
                        showResetConfirm = true
                    } label: {
                        Text("恢复默认形象")
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(.semibold)
                            .foregroundColor(Color.themeText.opacity(0.6))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("恢复默认形象，清空自定义图")
                    .confirmationDialog("恢复默认形象？",
                                        isPresented: $showResetConfirm,
                                        titleVisibility: .visible) {
                        Button("清空自定义图", role: .destructive) {
                            onReset()
                            dismiss()
                        }
                        Button("取消", role: .cancel) { }
                    } message: {
                        Text("已上传的三张图会被清掉。")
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
                        .foregroundColor(Color.themeTextSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.themeChevron)
            }
            .softCard(padding: 14, cornerRadius: 18)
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
                    // 草地抬高 15pt：让猫脚下露出完整一块草地，TabBar 也没那么贴
                    .frame(height: 245)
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
