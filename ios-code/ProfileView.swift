//
//  ProfileView.swift
//  LetGoRunPet
//
//  第 5 个 Tab：「我的」。
//  以前这个位置只有一个统计图，现在合并成一张个人主页：
//  档案 → 本周概览 → 统计（含周导航）→ 成长日志 → 设置。
//
//  所有数字都从 ExpStore 派生，页面本身不存任何统计值。
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ProfileView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var exp = ExpStore.shared
    @ObservedObject var account = AccountStore.shared
    @EnvironmentObject private var router: AppRouter

    @State private var showAccount = false
    @State private var showAppSettings = false

    @State private var showGrowthLog = false
    @State private var showDeleteData = false
    @State private var showBackup = false
    @State private var exportedURL: URL?
    @State private var showShare = false
    @State private var showingImporter = false
    @State private var importMessage = ""
    @State private var showImportAlert = false
    @State private var exportMessage = ""
    @State private var showExportAlert = false
    /// 选完文件先存着，等用户确认「会覆盖当前数据」再真的导入
    @State private var pendingImportURL: URL?
    @State private var showImportConfirm = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    pageContent
                }
            }
            .onAppear(perform: requestFullPageExport)
            .navigationTitle(L10n.string("我的"))
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Color.themeBg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(isPresented: $showGrowthLog) {
                GrowthLogView()
            }
            .sheet(isPresented: $showAccount) {
                AccountView()
            }
            .sheet(isPresented: $showAppSettings) {
                AppSettingsView()
            }
            .sheet(isPresented: $showDeleteData) {
                DeleteDataView()
            }
            .sheet(isPresented: $showBackup) {
                BackupView()
            }
            .sheet(isPresented: $showShare) {
                if let exportedURL {
                    ShareSheet(items: [exportedURL])
                }
            }
            .fileImporter(isPresented: $showingImporter,
                          allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    pendingImportURL = url
                    showImportConfirm = true
                case .failure:
                    importMessage = L10n.string("没有选到文件。")
                    showImportAlert = true
                }
            }
            .confirmationDialog(L10n.string("导入会覆盖当前数据"),
                                isPresented: $showImportConfirm,
                                titleVisibility: .visible) {
                Button(L10n.string("覆盖并导入"), role: .destructive) {
                    if let url = pendingImportURL {
                        performImport(url)
                    }
                    pendingImportURL = nil
                }
                Button(L10n.string("取消"), role: .cancel) { pendingImportURL = nil }
            } message: {
                Text(L10n.string("当前的经验、专注记录和成长日志会被这份备份替换，无法撤回。"))
            }
            .alert(L10n.string("导入数据"), isPresented: $showImportAlert) {
                Button(L10n.string("好"), role: .cancel) { }
            } message: {
                Text(importMessage)
            }
            .alert(L10n.string("导出数据"), isPresented: $showExportAlert) {
                Button(L10n.string("好"), role: .cancel) { }
            } message: {
                Text(exportMessage)
            }
        }
    }

    // MARK: - 页面内容（ScrollView 与整页导出共用）

    private var pageContent: some View {
        VStack(spacing: 16) {
            topCard
            weeklyOverview
            HeatmapView()
            // 多留一点空：下面的时间切换器只管统计图表，不该看着像管上面这张热力图；
            // 这段间距也刚好让首屏底边完整露出周切换器，不被 TabBar 咬掉
            StatsView(embedded: true)
                .padding(.top, 22)
            settingsCard
        }
        .padding(20)
    }

    // MARK: - 整页导出（仅 Debug，实现在 PageSnapshot.swift）

    private func requestFullPageExport() {
        #if DEBUG
        PageSnapshot.exportIfRequested(
            ZStack {
                Color.themeBg
                pageContent
            }
            .environmentObject(store)
            .environmentObject(router)
        )
        #endif
    }

    // MARK: - 顶部个人中心卡
    //  档案 + 宠物等级合成一张卡：两行各自可点（上行账号页、下行伙伴页），
    //  中间一条极浅的分隔线，不再是两张描边卡叠在一起。

    private var topCard: some View {
        VStack(spacing: 0) {
            profileRow

            Rectangle()
                .fill(Color.themeHairline)
                .frame(height: 1)
                .padding(.leading, 90)

            petRow
        }
        .softCard(padding: 0, cornerRadius: 24)
    }

    private var profileRow: some View {
        Button {
            showAccount = true
        } label: {
            HStack(spacing: 14) {
                AccountAvatarView(localImage: account.avatarImage,
                                  urlString: account.profile?.google?.pictureURL,
                                  symbol: "person.fill",
                                  size: 62,
                                  ringWidth: 0,
                                  fillColor: Color.themeGreen.opacity(0.10),
                                  contentInset: 2,
                                  symbolScale: 0.5)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(account.profile?.displayName ?? L10n.string("未创建档案"))
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)
                            .lineLimit(1)

                        if account.isSignedInWithGoogle {
                            Text("Google")
                                .font(.system(.caption2, design: .rounded).weight(.bold))
                                .foregroundColor(Color.themeGreen)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.themeGreen.opacity(0.14))
                                .cornerRadius(6)
                        }
                    }

                    if let mail = account.profile?.email, !mail.isEmpty {
                        Text(mail)
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(Color.themeTextSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color.themeChevron)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.format("账号，%@", "\(account.profile?.displayName ?? L10n.string("未创建档案"))"))
        .accessibilityValue(account.isSignedInWithGoogle ? L10n.string("已绑定 Google") : L10n.string("本机档案"))
        .accessibilityHint(L10n.string("打开账号页"))
    }

    private var petRow: some View {
        Button {
            router.tab = .pet
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color.themeGreen)

                    Text(store.pet.name)
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)

                    Text("Lv.\(store.pet.level)")
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.themeGreen)
                        .cornerRadius(6)

                    Spacer(minLength: 0)

                    Text("\(store.pet.exp) / \(store.pet.maxExp)")
                        .font(.system(.caption2, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(Color.themeTextSecondary)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color.themeChevron)
                        .accessibilityHidden(true)
                }

                expBar
            }
            .padding(.horizontal, 16)
            .padding(.top, 13)
            .padding(.bottom, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.format("宠物 %@，等级 %@", "\(store.pet.name)", "\(store.pet.level)"))
        .accessibilityValue(L10n.format("经验 %@ / %@", "\(store.pet.exp)", "\(store.pet.maxExp)"))
        .accessibilityHint(L10n.string("打开伙伴页"))
    }

    /// 经验条：自己画（ProgressView 默认底轨偏灰、颜色也不可控）
    private var expBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.themeExpTrack)

                Capsule()
                    .fill(Color.themeGreen)
                    .frame(width: max(0, geometry.size.width * progress))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private var progress: Double {
        guard store.pet.maxExp > 0 else { return 0 }
        return min(1, max(0, Double(store.pet.exp) / Double(store.pet.maxExp)))
    }

    // MARK: - 本周概览

    private var weeklyOverview: some View {
        let days = weekDays
        let lastWeek = previousWeekDays
        let minutes = days.reduce(0) { $0 + store.focusMinutes(on: $1) }
        let goals = days.reduce(0) { $0 + store.completionCount(on: $1) }
        let expGained = days.reduce(0) { $0 + store.exp.expEarned(on: $1) }
        // 上周同口径，用来给三个数字做参照
        let minutesBefore = lastWeek.reduce(0) { $0 + store.focusMinutes(on: $1) }
        let goalsBefore = lastWeek.reduce(0) { $0 + store.completionCount(on: $1) }
        let expBefore = lastWeek.reduce(0) { $0 + store.exp.expEarned(on: $1) }

        return VStack(alignment: .leading, spacing: 14) {
            // 「本周看板」固定看当前这一周，不受下面图表的时间切换器影响：
            // 名字里带「看板」就是为了和「第 N 周」那个切换器区分开
            Text(L10n.string("本周看板"))
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText.opacity(0.75))
                .accessibilityHidden(true)

            if isWeekEmpty {
                // 全 0 时四个 0 并排只显得像坏数据，直接换成一个入口
                emptyWeekBoard
            } else {
                HStack(alignment: .top, spacing: 8) {
                    tile(title: L10n.string("专注"), value: "\(minutes)", unit: L10n.string("分钟"),
                         delta: weekDelta(current: minutes, previous: minutesBefore))
                    tile(title: L10n.string("完成目标"), value: "\(goals)", unit: L10n.string("个"),
                         delta: weekDelta(current: goals, previous: goalsBefore))
                    tile(title: L10n.string("获得经验"), value: "\(expGained)", unit: "exp",
                         delta: weekDelta(current: expGained, previous: expBefore))
                    tile(title: L10n.string("连续天数"), value: "\(streak)", unit: L10n.string("天"))
                }
            }
        }
        .softCard(padding: 18, cornerRadius: 24)
    }

    /// 本周三个指标全 0：看板换成入口，别摆四个 0
    private var isWeekEmpty: Bool {
        let days = weekDays
        let minutes = days.reduce(0) { $0 + store.focusMinutes(on: $1) }
        let goals = days.reduce(0) { $0 + store.completionCount(on: $1) }
        let expGained = days.reduce(0) { $0 + store.exp.expEarned(on: $1) }
        return minutes == 0 && goals == 0 && expGained == 0
    }

    /// 本周还剩几天（含今天）：周一 7 … 周日 1。跟着日期走，不能写死。
    private var daysLeftInWeek: Int {
        let weekday = Calendar.current.component(.weekday, from: Date())   // 1 = 周日 … 7 = 周六
        return 7 - ((weekday + 5) % 7)
    }

    /// 空态：一句「还剩几天，从一段 25 分钟开始」+ 一个入口。
    /// 空态允许一句话，只写状态和下一步，不写用法科普。
    private var emptyWeekBoard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.format("这周还有 %@ 天，从一段 25 分钟开始", "\(daysLeftInWeek)"))
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                router.tab = .focus
            } label: {
                Text(L10n.string("开始第一段专注"))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeCard)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.themeGreen)
                    .cornerRadius(14)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("开始第一段专注"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    struct WeekDelta {
        let text: String
        let isUp: Bool

        /// VoiceOver 用的说法：↑18% → 比上周上升 18%
        var spokenText: String {
            if text == "持平" { return L10n.string("与上周持平") }
            if text == "新增" { return L10n.string("上周没有记录，本周新增") }
            let percent = text.dropFirst()
            return isUp ? L10n.format("比上周上升 %@", "\(percent)") : L10n.format("比上周下降 %@", "\(percent)")
        }
    }

    /// 和上周比。上周有数就算百分比；上周是 0 而本周有数，说「新增」而不是什么都不显示
    /// （0 → 45 分钟正是最该被看见的一次进步，可惜百分比算不出来）。
    private func weekDelta(current: Int, previous: Int) -> WeekDelta? {
        if previous == 0 {
            return current > 0 ? WeekDelta(text: L10n.string("新增"), isUp: true) : nil
        }
        guard previous != current else { return WeekDelta(text: L10n.string("持平"), isUp: true) }
        let change = Int((Double(current - previous) / Double(previous) * 100).rounded())
        guard change != 0 else { return WeekDelta(text: L10n.string("持平"), isUp: true) }
        return WeekDelta(text: change > 0 ? "↑\(change)%" : "↓\(abs(change))%",
                         isUp: change > 0)
    }

    /// 上周的同样七天（周一到周日）
    private var previousWeekDays: [Date] {
        let calendar = Calendar.current
        return weekDays.compactMap { calendar.date(byAdding: .day, value: -7, to: $0) }
    }

    private var weekDays: [Date] {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let today = Calendar.current.startOfDay(for: Date())
        let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// 连续天数：从今天（或昨天）往前数，连续有记录的天数
    private var streak: Int {
        let calendar = Calendar.current
        let daysWithEvents = Set(exp.database.ledger.map { calendar.startOfDay(for: $0.at) })
        guard !daysWithEvents.isEmpty else { return 0 }

        var day = calendar.startOfDay(for: Date())
        if !daysWithEvents.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day),
                  daysWithEvents.contains(yesterday) else { return 0 }
            day = yesterday
        }

        var count = 0
        while daysWithEvents.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    private func tile(title: String,
                     value: String,
                     unit: String,
                     delta: WeekDelta? = nil) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Color.themeText)

                Text(unit)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(Color.themeTextQuaternary)
            }

            Text(title)
                .font(.system(size: 11, design: .rounded).weight(.medium))
                .foregroundColor(Color.themeTextTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            // 和上周同口径比，只在有上周数据时出现
            if let delta {
                Text(delta.text)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(delta.isUp ? Color.themeGreen : Color.themeTextQuaternary)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.format("本周看板%@", "\(title)"))
        .accessibilityValue("\(value) \(unit)" + (delta.map { "，\($0.spokenText)" } ?? ""))
    }

    // MARK: - 设置

    private var settingsCard: some View {
        VStack(spacing: 0) {
            row(icon: "gearshape.fill", title: L10n.string("设置")) {
                showAppSettings = true
            }

            divider

            row(icon: "person.crop.circle", title: L10n.string("账号")) {
                showAccount = true
            }

            divider

            row(icon: "leaf.fill", title: L10n.string("成长日志")) {
                showGrowthLog = true
            }

            divider

            // 后四行包一层 Group：VStack 的直接子视图必须留在 10 个以内
            // （7 行 + 6 条分隔线 = 13 会报 Extra argument in call），
            // Group 只占一个位置，布局和间距都不变。
            Group {
                row(icon: "square.and.arrow.up", title: L10n.string("导出数据")) {
                    exportData()
                }

                divider

                row(icon: "square.and.arrow.down", title: L10n.string("导入数据")) {
                    showingImporter = true
                }

                divider

                row(icon: "clock.arrow.circlepath", title: L10n.string("本机备份")) {
                    showBackup = true
                }

                divider

                row(icon: "trash", title: L10n.string("删除我的数据"), danger: true) {
                    showDeleteData = true
                }
            }
        }
        .softCard(padding: 0, cornerRadius: 24)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.themeHairline)
            .frame(height: 1)
            .padding(.leading, 52)
    }

    /// 行：图标 + 标题 + 箭头。不再带 detail——说明文字一律删，信息在点进去那一页。
    private func row(icon: String,
                     title: String,
                     danger: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(danger ? Color.themeDanger : Color.themeGreen)
                    .frame(width: 28, height: 28)
                    .background(Color.themeBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(title)
                    .font(.system(.subheadline, design: .rounded)
                        .weight(danger ? .regular : .medium))
                    .foregroundColor(danger ? Color.themeDanger : Color.themeText)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color.themeChevron)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    /// 导出文件名里的日期：2026-11-22-0430
    private static let backupDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        return formatter
    }()

    // MARK: - 导出

    private func exportData() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(exp.database) else {
            exportMessage = L10n.string("数据没能转成文件，导出失败。")
            showExportAlert = true
            return
        }

        let stamp = Self.backupDateFormatter.string(from: Date())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LetGoRunPet-backup-\(stamp).json")
        do {
            try data.write(to: url, options: .atomic)
            exportedURL = url
            showShare = true
        } catch {
            exportedURL = nil
            exportMessage = L10n.string("写文件失败（可能是空间不够），这次没有导出成功。")
            showExportAlert = true
        }
    }

    /// 真正执行导入。成功时覆盖当前数据（旧数据会留在 .bak 里），失败只说原因不覆盖。
    private func performImport(_ url: URL) {
        do {
            let count = try exp.importDatabase(from: url)
            importMessage = L10n.format("已恢复 %@ 条经验记录。", "\(count)")
        } catch {
            importMessage = error.localizedDescription
        }
        showImportAlert = true
    }
}

/// 系统分享面板（导出 JSON 用）
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}
