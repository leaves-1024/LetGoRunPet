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

struct ProfileView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var exp = ExpStore.shared
    @ObservedObject var account = AccountStore.shared
    @EnvironmentObject private var router: AppRouter

    @State private var showAccount = false
    @State private var showAppSettings = false

    @State private var showGrowthLog = false
    @State private var showClearConfirm = false
    @State private var exportedURL: URL?
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        userCard
                        petCard
                        overviewGrid
                        HeatmapView()
                        StatsView(embedded: true)
                        settingsCard
                    }
                    .padding(20)
                }
            }
            .navigationTitle("我的")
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
            .confirmationDialog("确定清除所有学习数据？",
                                isPresented: $showClearConfirm,
                                titleVisibility: .visible) {
                Button("清除数据", role: .destructive) {
                    exp.resetAll()
                }
                Button("取消", role: .cancel) { }
            } message: {
                Text("专注记录、经验账本、成长日志都会清空，且无法恢复。错题本与目标不受影响。")
            }
            .sheet(isPresented: $showShare) {
                if let exportedURL {
                    ShareSheet(items: [exportedURL])
                }
            }
        }
    }

    // MARK: - 用户卡（我的页顶部：这里放"人"，不是宠物）

    private var userCard: some View {
        HStack(spacing: 14) {
            AccountAvatarView(localImage: account.avatarImage,
                              urlString: account.profile?.google?.pictureURL,
                              symbol: "person.fill",
                              size: 62)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(account.profile?.displayName ?? "未创建档案")
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)

                    if account.isSignedInWithGoogle {
                        Text("Google")
                            .font(.system(.caption2, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeGreen)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.themeGreen.opacity(0.16))
                            .cornerRadius(6)
                    }
                }

                Text(account.profile == nil ? "点右边「编辑」创建档案" : account.identitySummary)
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button {
                showAccount = true
            } label: {
                Text("编辑")
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.themeBg)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.themeBorder, lineWidth: 1.5)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    // MARK: - 宠物小卡（一行，点一下跳到「伙伴」页）

    private var petCard: some View {
        Button {
            router.tab = .pet
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Color.themeBg)
                    Circle().stroke(Color.themeBorder, lineWidth: 1.5)
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.themeGreen)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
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
                    }

                    ProgressView(value: progress)
                        .tint(Color.themeGreen)
                        .scaleEffect(x: 1, y: 1.3, anchor: .center)
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(store.pet.exp) / \(store.pet.maxExp)")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.55))
                    Text("我的宠物")
                        .font(.system(size: 9, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.35))
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color.themeBorder)
            }
            .padding(14)
            .background(Color.themeCard)
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.themeBorder, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private var progress: Double {
        guard store.pet.maxExp > 0 else { return 0 }
        return min(1, max(0, Double(store.pet.exp) / Double(store.pet.maxExp)))
    }

    // MARK: - 本周概览

    private var overviewGrid: some View {
        let days = weekDays
        let minutes = days.reduce(0) { $0 + store.focusMinutes(on: $1) }
        let goals = days.reduce(0) { $0 + store.completionCount(on: $1) }
        let expGained = days.reduce(0) { $0 + store.exp.expEarned(on: $1) }

        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                   GridItem(.flexible(), spacing: 12)],
                         spacing: 12) {
            tile(title: "专注", value: "\(minutes)", unit: "分钟")
            tile(title: "完成目标", value: "\(goals)", unit: "个")
            tile(title: "获得经验", value: "\(expGained)", unit: "exp")
            tile(title: "连续天数", value: "\(streak)", unit: "天")
        }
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

    private func tile(title: String, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Text(unit)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.themeCard)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    // MARK: - 设置

    private var settingsCard: some View {
        VStack(spacing: 0) {
            row(icon: "gearshape.fill", title: "设置", detail: "语言 · 外观") {
                showAppSettings = true
            }

            divider

            row(icon: "person.crop.circle", title: "账号", detail: account.identitySummary) {
                showAccount = true
            }

            divider

            row(icon: "leaf.fill", title: "成长日志", detail: "看经验从哪来") {
                showGrowthLog = true
            }

            divider

            row(icon: "square.and.arrow.up", title: "导出数据", detail: "JSON 备份") {
                exportData()
            }

            divider

            row(icon: "trash", title: "清除数据", detail: "不可恢复", danger: true) {
                showClearConfirm = true
            }

            divider

            row(icon: "info.circle", title: "关于", detail: "LetGoRunPet · 课程项目", action: nil)
        }
        .background(Color.themeCard)
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.themeBorder.opacity(0.4))
            .frame(height: 1)
            .padding(.leading, 52)
    }

    private func row(icon: String,
                     title: String,
                     detail: String,
                     danger: Bool = false,
                     action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(danger ? .red : Color.themeGreen)
                    .frame(width: 28, height: 28)
                    .background(Color.themeBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(title)
                    .font(.system(.subheadline, design: .rounded).weight(.medium))
                    .foregroundColor(danger ? .red : Color.themeText)

                Spacer()

                Text(detail)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.45))

                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color.themeBorder)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    // MARK: - 导出

    private func exportData() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(exp.database) else { return }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LetGoRunPet-backup.json")
        do {
            try data.write(to: url, options: .atomic)
            exportedURL = url
            showShare = true
        } catch {
            exportedURL = nil
        }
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
