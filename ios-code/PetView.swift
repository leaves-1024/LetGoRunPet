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

/// 量底部常驻经验卡的高度：滚动内容按「一屏减去卡片」对齐，多出来的空间留在顶部
private struct PetBottomCardHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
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
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var energy = EnergyStore.shared

    /// 当前皮肤 id（新键）
    @AppStorage("selectedSkinID") private var selectedSkinID: String = ""
    /// 旧键：只读，用于把老用户的选择迁移过来（cat / official）
    @AppStorage("selectedDefaultSkin") private var selectedSkin: String = "cat"

    /// 自定义皮肤的素材仓（用户可以存好几套）
    @ObservedObject private var customLibrary = CustomSkinLibrary.shared

    // MARK: 断签记录
    @AppStorage("lastOpenDate") private var lastOpenDate: Double = 0

    // MARK: 状态
    /// 头部变脸（只在头被按下时为 true）
    @State private var isPressed = false
    /// 头部当前是否有手指按着（防止 onChanged 重复触发）
    @State private var isHeadDown = false
    /// 连点/回弹时作废上一轮延时任务用
    @State private var pressToken = 0
    @State private var bubbleText: String?
    @State private var bubbleID = UUID()
    @State private var pendingAbsenceDays: Int?
    @State private var showCustomize = false
    /// 面板正在编辑哪一套自定义皮肤（空＝当前还没有任何一套）
    @State private var customizeRecordID = ""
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
    /// 升级时头顶那圈星光（只放一次，不循环）
    @State private var showLevelUpSparkle = false
    /// 连点计数（判断 3 连击）
    @State private var bodyTapCount = 0
    @State private var lastBodyTapAt: Date = .distantPast
    /// 上一次的账本条数，用来感知"刚获得经验"
    @State private var lastLedgerCount = 0
    /// 上一条说过的台词，避免连续重复
    @State private var lastSpokenLine: String?
    /// 上一次出过问候的时段（0-4 深夜 / 5-10 早 / 11-13 午 / 14-17 下午 / 18-22 晚）
    @State private var lastGreetingBucket: Int?
    /// 底部常驻经验卡的高度（含下边距），用来把滚动内容贴到它上面
    @State private var bottomCardHeight: CGFloat = 0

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

    var body: some View {
        #if DEBUG
        // 录屏时外面没法注入点击，靠一条通知让伙伴页「被点了一下」
        petContent
            .onReceive(NotificationCenter.default.publisher(for: .debugPetTap)) { _ in
                handleBodyTap()
            }
        #else
        petContent
        #endif
    }

    private var petContent: some View {
        ZStack(alignment: .topTrailing) {
            CozyBackground()
            energyAmbient

            GeometryReader { geo in
                ScrollView(showsIndicators: false) {
                    pageBody
                        .padding(.bottom, 10)
                        // 内容不满一屏时贴着经验卡：多出来的空留在顶部，
                        // 不再在「邀请卡」和「经验卡」之间空一大块
                        .frame(minHeight: max(0, geo.size.height - bottomCardHeight),
                               alignment: .bottom)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    // 经验卡常驻在 TabBar 之上：小屏、英文长文案都不会再被切
                    expCard
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                        .background(
                            GeometryReader { proxy in
                                Color.clear.preference(key: PetBottomCardHeightKey.self,
                                                       value: proxy.size.height)
                            }
                        )
                }
            }
            .onPreferenceChange(PetBottomCardHeightKey.self) { bottomCardHeight = $0 }

            topButtons
        }
        .onAppear {
            syncSkinAssets()
            prepareAbsenceRecord()
            lastLedgerCount = store.exp.database.ledger.count

            // 等级比上次看到的高：当场给一次反馈（触感 + 星光 + 一句台词），
            // 不再等用户点它 —— 升级这件事本身就是要主动说的，且只放一次。
            if store.pet.level > lastSeenLevel {
                pendingLevelUp = true
                playLevelUpFeedback()
            }
            lastSeenLevel = store.pet.level

            // 活力是懒加载的：把离开这段时间的自然回归补上
            energy.settleIfNeeded()
            // 状态台词每次启动只说一次，来回切 Tab 不再重复
            if pendingLevelUp {
                // 升级优先：这次启动只说升级那一句，活力台词让位
                pendingLevelUp = false
                hasSpokenEnergyLine = true
                let line = PetLines.justLeveledUp(excluding: lastSpokenLine)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    if bubbleText == nil { presentBubble(line) }
                }
            } else if !hasSpokenEnergyLine {
                hasSpokenEnergyLine = true
                let line = PetLines.energy(tier: energy.tier, excluding: lastSpokenLine)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    if bubbleText == nil { presentBubble(line) }
                }
            }

            #if DEBUG
            // 截图用：`-openCustomize` 直接把自定义面板打开，方便 CI 拍到这个 Sheet
            if ProcessInfo.processInfo.arguments.contains("-openCustomize") {
                customizeRecordID = customLibrary.activeRecord?.id
                    ?? customLibrary.create(name: L10n.string("我的皮肤 1")).id
                showCustomize = true
            }
            // 截图用：`-openSkinPicker` 打开皮肤列表，拍五套皮肤的选择器
            if ProcessInfo.processInfo.arguments.contains("-openSkinPicker") {
                showSkinPicker = true
            }
            // 自测用：不用真去攒经验，直接放一遍升级反馈（星光 + 触感）
            if ProcessInfo.processInfo.arguments.contains("-forceLevelUp") {
                playLevelUpFeedback()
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
        .onChange(of: customLibrary.items) { _ in
            // 传图 / 清空 / 改名 / 微调之后，丢掉缓存重新读图和缩略图
            SkinCatalog.shared.invalidateCustomSkins()
            syncSkinAssets()
        }
        .alert(L10n.string("给伙伴改个名字"), isPresented: $showRename) {
            TextField(L10n.string("名字"), text: $nameDraft)
            Button(L10n.string("保存")) {
                store.renamePet(nameDraft)
            }
            Button(L10n.string("取消"), role: .cancel) { }
        } message: {
            Text(L10n.string("名字留空不会生效。"))
        }
    }

    // MARK: - 页面内容（ScrollView 与整页导出共用）

    /// 整页导出用：内容按文档顺序排完，经验卡跟在后面（导出不经过 ScrollView）。
    private var pageContent: some View {
        VStack(spacing: 10) {
            pageBody
            expCard
        }
        .padding(.horizontal, 20)
    }

    /// 滚动区：只有宠物和入口。经验卡固定在底部，不再随内容一起被顶出屏幕。
    /// 以前整页塞进 ScrollView，小屏（或英文长文案）上经验卡会被 TabBar 切掉一截，
    /// 见 `docs/待验证.md` 批次 4 #8。
    private var pageBody: some View {
        VStack(spacing: 10) {
            // 顶部空带：给右上角两个圆按钮让位，气泡浮在这条带上、不占高度
            topBand

            // 宠物展示：身体 + 头部
            petStage

            // 名字 + 等级（名字旁边的铅笔可以改名）
            nameBlock

            // 今天还没一起专注过：把「宠物」和「专注」连起来。有专注就不再出现，也不留空位
            if store.exp.todayRealMinutes == 0 {
                focusInvite
            }
        }
        .padding(.horizontal, 20)
    }

    /// 44pt 空带（= 右上圆按钮高度）+ 气泡。
    /// 气泡走 overlay，说话时内容不往下跳，也不再多占 62pt 把经验卡挤出屏幕。
    private var topBand: some View {
        Color.clear
            .frame(height: 44)
            .overlay(alignment: .bottom) {
                bubbleLayer
            }
    }

    /// 名字 + 等级（名字旁边的铅笔可以改名）
    private var nameBlock: some View {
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
                .accessibilityLabel(L10n.string("给伙伴改名"))
            }

            Text("Lv.\(store.pet.level)")
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeCard)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.themeGreen)
                .cornerRadius(14)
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

    // MARK: - 宠物展示（身体在底、头部在上；头/身交互区各自独立）

    /// 视觉层与交互层分离：
    /// - 皮肤切换：旧皮肤瞬隐（靠 .id 重建），新皮肤从 0.9 弹簧放大（不做交叉淡变，不叠影）
    /// - 头 / 身：命中区各自绑定手势，点头只变脸，点身体只弹跳
    private var petStage: some View {
        ZStack {
            ZStack {
                // 内置皮肤和自定义皮肤走同一条路：都是 SkinCharacter + SkinDefinition
                if let skinAssets {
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
                .accessibilityLabel(L10n.string("有点困"))
            }

            // 升级：头顶亮一圈星光（一次性，不循环）
            levelUpSparkles
                .offset(y: -40)
        }
        .frame(width: 300, height: 320)
    }

    /// 升级用的星光：六个点从中心散开一次。`allowsHitTesting(false)` 保证不挡摸头手势。
    private var levelUpSparkles: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                let angle = Double(index) * .pi / 3
                Image(systemName: "sparkle")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.themeYellow)
                    .offset(x: CGFloat(cos(angle)) * (showLevelUpSparkle ? 62 : 12),
                            y: CGFloat(sin(angle)) * (showLevelUpSparkle ? 44 : 10))
                    .opacity(showLevelUpSparkle ? 1 : 0)
                    .scaleEffect(showLevelUpSparkle ? 1 : 0.45)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

    /// 打开皮肤选择器（4 套内置皮肤 + 自定义，缺素材的显示为「未安装」）
    private var skinButton: some View {
        roundButton("paintpalette.fill") { showSkinPicker = true }
            .accessibilityLabel(L10n.string("选择皮肤"))
            .sheet(isPresented: $showSkinPicker) {
                SkinPickerView(selectedID: $selectedSkinID)
            }
    }

    // MARK: - 自定义入口（自定义皮肤的图从这里上传）

    private var customizeButton: some View {
        roundButton("slider.horizontal.3") {
            // 还没有任何一套自定义皮肤时先建一套，面板才有东西可编辑
            if let record = customLibrary.activeRecord {
                customizeRecordID = record.id
            } else {
                customizeRecordID = customLibrary.create().id
            }
            showCustomize = true
        }
        .accessibilityLabel(L10n.string("自定义皮肤"))
        .sheet(isPresented: $showCustomize) {
            PetCustomizeSheet(library: customLibrary, recordID: customizeRecordID) { recordID in
                // 传完直接切到这套皮肤，不用再去列表里挑一次
                SkinCatalog.shared.invalidateCustomSkins()
                if let record = customLibrary.record(id: recordID), record.isReady {
                    customLibrary.setActive(recordID)
                    selectedSkinID = SkinCatalog.customSkinID(recordID: recordID)
                }
                syncSkinAssets()
            }
        }
    }

    // MARK: - 经验值

    /// 今天还没专注过时的一个入口：点它切到专注页。
    /// 样式逐项对齐 `PetCustomizeSheet.customizeRow`（44×44 图标底、.body/.caption、13pt 箭头），
    /// 不在这里另发明一套行样式。
    /// 只切 Tab、不直接起计时：默认时长 / 暂停 / 离开结算都在 FocusView 自己的状态机里。
    private var focusInvite: some View {
        Button {
            router.tab = .focus
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "timer")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Color.themeGreen)
                    .frame(width: 44, height: 44)
                    .background(Color.themeBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.string("今天还没一起专注过"))
                        .font(.system(.body, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText)

                    Text(L10n.string("点一下去定 25 分钟"))
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(Color.themeTextSecondary)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.themeChevron)
            }
            .softCard(padding: 14, cornerRadius: 18)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.string("今天还没一起专注过，去专注页"))
        .accessibilityAddTraits(.isButton)
    }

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

                // 活力值放到经验这一行的右侧：单独占一行会把「成长日志」挤出首屏
                energyInline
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
                    Text(L10n.string("成长日志"))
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

    /// 活力值。以前它只影响经验倍率和氛围，界面上完全看不见；
    /// 现在贴在经验这一行的右侧，不额外占高度，也不再加第二条进度条（经验已经是条）。
    private var energyInline: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(energyTint)
                .frame(width: 6, height: 6)

            Text("\(energy.value)")
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundColor(Color.themeText)

            Text("·")
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeTextQuaternary)

            Text(energyTierText)
                .font(.system(.footnote, design: .rounded).weight(.medium))
                .foregroundColor(energyTint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("活力") + " \(energy.value)，" + energyTierText)
    }

    private var energyTierText: String {
        switch energy.tier {
        case .energized: return L10n.string("元氣")
        case .steady: return L10n.string("平穩")
        case .sleepy: return L10n.string("睏倦")
        }
    }

    private var energyTint: Color {
        switch energy.tier {
        case .energized: return Color.themeGreen
        case .steady: return Color.themeTextTertiary
        case .sleepy: return Color.orange.opacity(0.85)
        }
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

    // MARK: - 身体交互（只说话，不碰头部变脸）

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


    // MARK: - 升级反馈

    /// 升级时的一次性反馈：成功触感 + 头顶星光散开一次。
    /// 不弹窗、不循环、不重放；下一次升等才会再触发。
    private func playLevelUpFeedback() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        showLevelUpSparkle = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.62)) {
            showLevelUpSparkle = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
            withAnimation(.easeOut(duration: 0.45)) {
                showLevelUpSparkle = false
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

}

// MARK: - 自定义面板（Sheet）

struct PetCustomizeSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// 自定义皮肤的素材仓：面板只改其中一套，id 由外面传进来
    @ObservedObject var library: CustomSkinLibrary
    let recordID: String
    /// 传完图之后回调（父视图用它切到这套皮肤）
    var onUpload: (String) -> Void = { _ in }

    @State private var bodyItem: PhotosPickerItem?
    @State private var headNormalItem: PhotosPickerItem?
    @State private var headClickItem: PhotosPickerItem?

    @State private var showBodyPicker = false
    @State private var showHeadNormalPicker = false
    @State private var showHeadClickPicker = false
    @State private var showClearConfirm = false
    @State private var showDeleteConfirm = false

    /// 名字先写进草稿，回车或关面板时才提交，避免每敲一个字就重载一次皮肤图
    @State private var nameDraft = ""
    /// 预览用的两张图（只在图片路径变化时重读）
    @State private var previewBody: UIImage?
    @State private var previewHead: UIImage?

    private var record: CustomSkinRecord? { library.record(id: recordID) }
    private var uploaded: Set<CustomSkinPart> { record?.uploadedParts ?? [] }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        previewCard
                        nameCard
                        layoutCard
                        imageCards
                        dangerButtons
                        Spacer(minLength: 0)
                    }
                    .padding(20)
                }
            }
            .navigationTitle(record?.name ?? L10n.string("自定义皮肤"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("完成")) {
                        commitName()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .tint(Color.themeGreen)
                }
            }
        }
        .onAppear {
            nameDraft = record?.name ?? ""
            reloadPreview()
        }
        .onChange(of: record?.bodyPath) { _ in reloadPreview() }
        .onChange(of: record?.headNormalPath) { _ in reloadPreview() }
        .onDisappear { commitName() }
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
            handle(newItem, part: .body)
        }
        .onChange(of: headNormalItem) { newItem in
            handle(newItem, part: .headNormal)
        }
        .onChange(of: headClickItem) { newItem in
            handle(newItem, part: .headClick)
        }
    }

    // MARK: - 预览

    /// 实时预览：和 PetView 里用的是同一套 scale / offset 语义，所以这里看到的就是宠物页上的样子
    private var previewCard: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.themeBg)

                if let body = previewBody, let head = previewHead {
                    ZStack {
                        Image(uiImage: body)
                            .resizable()
                            .scaledToFit()
                        Image(uiImage: head)
                            .resizable()
                            .scaledToFit()
                    }
                    .frame(width: 120, height: 120)
                    .scaleEffect(record?.scale ?? 1)
                    .offset(y: (record?.offsetY ?? 0) * 120 / 320)
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundColor(Color.themeText.opacity(0.3))
                        Text(L10n.string("身体和常态头都传了就有预览"))
                            .font(.system(.caption2, design: .rounded))
                            .foregroundColor(Color.themeTextSecondary)
                    }
                }
            }
            .frame(height: 148)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.themeBorder, lineWidth: 2)
            )

            Text(L10n.string("三张图用同一尺寸的画布（320×320），自己留好白边，App 直接叠在一起。尺寸对不齐就用下面的缩放和上下位置补。"))
                .font(.system(.caption2, design: .rounded))
                .foregroundColor(Color.themeTextSecondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - 名字

    private var nameCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "tag.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color.themeGreen)

            TextField(L10n.string("给这套皮肤起个名字"), text: $nameDraft)
                .font(.system(.body, design: .rounded))
                .foregroundColor(Color.themeText)
                .submitLabel(.done)
                .onSubmit { commitName() }
        }
        .softCard(padding: 14, cornerRadius: 18)
    }

    // MARK: - 位置微调

    private var layoutCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.string("大小"))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText)
                Spacer()
                Text(String(format: "%.2f×", Double(record?.scale ?? 1)))
                    .font(.system(.caption, design: .rounded).weight(.medium))
                    .monospacedDigit()
                    .foregroundColor(Color.themeTextSecondary)
            }

            Slider(value: scaleBinding,
                   in: Double(CustomSkinRecord.minScale)...Double(CustomSkinRecord.maxScale))
                .tint(Color.themeGreen)

            HStack {
                Text(L10n.string("上下位置"))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText)
                Spacer()
                Text("\(Int((record?.offsetY ?? 0).rounded()))")
                    .font(.system(.caption, design: .rounded).weight(.medium))
                    .monospacedDigit()
                    .foregroundColor(Color.themeTextSecondary)
            }

            Slider(value: offsetBinding,
                   in: Double(-CustomSkinRecord.maxOffsetY)...Double(CustomSkinRecord.maxOffsetY))
                .tint(Color.themeGreen)

            Button {
                library.adjust(recordID, scale: 1, offsetY: 0)
            } label: {
                Text(L10n.string("还原"))
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeTextSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("还原缩放和位置"))
        }
        .softCard(padding: 14, cornerRadius: 18)
    }

    private var scaleBinding: Binding<Double> {
        Binding(get: { Double(record?.scale ?? 1) },
                set: { library.adjust(recordID, scale: CGFloat($0)) })
    }

    private var offsetBinding: Binding<Double> {
        Binding(get: { Double(record?.offsetY ?? 0) },
                set: { library.adjust(recordID, offsetY: CGFloat($0)) })
    }

    // MARK: - 三张图

    private var imageCards: some View {
        VStack(spacing: 10) {
            ForEach(CustomSkinPart.allCases, id: \.self) { part in
                customizeRow(title: part.title,
                             subtitle: part.subtitle,
                             icon: part.icon,
                             done: uploaded.contains(part)) {
                    switch part {
                    case .body:       showBodyPicker = true
                    case .headNormal: showHeadNormalPicker = true
                    case .headClick:  showHeadClickPicker = true
                    }
                }
            }

            Text(L10n.string("身体 + 常态头传齐就能用；点击头不传就沿用常态头。"))
                .font(.system(.caption2, design: .rounded))
                .foregroundColor(Color.themeTextSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
        }
    }

    private var dangerButtons: some View {
        VStack(spacing: 10) {
            if !uploaded.isEmpty {
                Button {
                    showClearConfirm = true
                } label: {
                    Text(L10n.string("清空这三张图"))
                        .font(.system(.subheadline, design: .rounded))
                        .fontWeight(.semibold)
                        .foregroundColor(Color.themeDanger.opacity(0.85))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("清空这三张图"))
                .confirmationDialog(L10n.string("清空这三张图？"),
                                    isPresented: $showClearConfirm,
                                    titleVisibility: .visible) {
                    Button(L10n.string("清空"), role: .destructive) {
                        library.clear(recordID)
                        reloadPreview()
                    }
                    Button(L10n.string("取消"), role: .cancel) { }
                } message: {
                    Text(L10n.string("清空后这套皮肤会变回「未上传」，其他皮肤不受影响。"))
                }
            }

            Button {
                showDeleteConfirm = true
            } label: {
                Text(L10n.string("删除这套皮肤"))
                    .font(.system(.subheadline, design: .rounded))
                    .fontWeight(.semibold)
                    .foregroundColor(Color.themeDanger.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("删除这套皮肤"))
            .confirmationDialog(deleteTitle,
                                isPresented: $showDeleteConfirm,
                                titleVisibility: .visible) {
                Button(L10n.string("删除"), role: .destructive) {
                    commitName(force: true)
                    library.delete(recordID)
                    dismiss()
                }
                Button(L10n.string("取消"), role: .cancel) { }
            } message: {
                Text(L10n.string("三张图和这套的微调会一起删掉，删了不能恢复。"))
            }
        }
    }

    // MARK: - 工具

    private var deleteTitle: String {
        let name = record?.name ?? L10n.string("这套皮肤")
        return L10n.format("删除「%@」？", "\(name)")
    }

    private func commitName(force: Bool = false) {
        guard let current = record else { return }
        let trimmed = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if force || (!trimmed.isEmpty && trimmed != current.name) {
            library.rename(recordID, to: trimmed)
        }
    }

    private func reloadPreview() {
        guard let record = record else {
            previewBody = nil
            previewHead = nil
            return
        }
        previewBody = CustomSkinRecord.exists(record.bodyPath)
            ? UIImage(contentsOfFile: record.bodyPath) : nil
        previewHead = CustomSkinRecord.exists(record.headNormalPath)
            ? UIImage(contentsOfFile: record.headNormalPath) : nil
    }

    private func customizeRow(title: String,
                              subtitle: String,
                              icon: String,
                              done: Bool,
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

                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color.themeGreen)
                        .accessibilityLabel(L10n.string("已上传"))
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.themeChevron)
            }
            .softCard(padding: 14, cornerRadius: 18)
        }
        .buttonStyle(.plain)
    }

    private func handle(_ item: PhotosPickerItem?, part: CustomSkinPart) {
        guard let item else { return }

        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                await MainActor.run {
                    if library.save(image, part: part, recordID: recordID) {
                        // 传图后这套才算可用，父视图据此切过来
                        onUpload(recordID)
                    }
                    switch part {
                    case .body:       bodyItem = nil
                    case .headNormal: headNormalItem = nil
                    case .headClick:  headClickItem = nil
                    }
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
            .environmentObject(AppRouter())
    }
}
