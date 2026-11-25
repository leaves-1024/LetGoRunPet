//
//  GrowthLogView.swift
//  LetGoRunPet
//
//  宠物成长日志：把经验账本按天摊开，让"经验"从数字变成一条看得见的时间线。
//  数据源只有一个 —— ExpStore 的账本（不另建表），所以日志永远不会和等级/统计对不上。
//

import SwiftUI

struct GrowthLogView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var exp = ExpStore.shared

    /// 只展示最近 30 天
    private let windowDays = 30

    private var calendar: Calendar { Calendar.current }

    /// 按来源筛。nil = 全部
    @State private var sourceFilter: ExpSource? = nil

    private var startDate: Date {
        calendar.date(byAdding: .day, value: -(windowDays - 1),
                      to: calendar.startOfDay(for: Date())) ?? Date()
    }

    /// 窗口内全部账本，不管筛选
    private var windowRecords: [ExpAwardRecord] {
        exp.database.ledger.filter { $0.at >= startDate }
    }

    /// 过完筛选的账本：列表和汇总都只认这一份，数字才和看到的一致
    private var filteredRecords: [ExpAwardRecord] {
        windowRecords.filter { sourceFilter == nil || sourceFilter == $0.source }
    }

    /// 窗口内的账本，按天分组、天内按时间倒序
    private var groups: [DayGroup] {
        let byDay = Dictionary(grouping: filteredRecords) { calendar.startOfDay(for: $0.at) }

        return byDay
            .map { day, items in
                DayGroup(day: day,
                         items: items.sorted { $0.at > $1.at },
                         total: items.reduce(0) { $0 + $1.amount })
            }
            .sorted { $0.day > $1.day }
    }

    private var totalExp: Int {
        groups.reduce(0) { $0 + $1.total }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                if windowRecords.isEmpty {
                    emptyState
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 16) {
                            filterChips
                            summaryCard

                            if groups.isEmpty {
                                filteredEmpty
                            } else {
                                ForEach(groups) { group in
                                    dayCard(group)
                                }
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle(L10n.string("成长日志"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("完成")) { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
        }
    }

    // MARK: - 来源筛选

    /// 用下标遍历：`ExpSource?` 当 id 不好使，顺序又是固定的
    private var filterOptions: [ExpSource?] { [nil, .focus, .goal, .review, .task] }

    private func filterTitle(_ source: ExpSource?) -> String {
        guard let source = source else { return L10n.string("全部") }
        switch source {
        case .focus:  return L10n.string("专注")
        case .goal:   return L10n.string("目标")
        case .review: return L10n.string("复习")
        case .task:   return L10n.string("任务")
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filterOptions.indices, id: \.self) { index in
                    let option = filterOptions[index]
                    chip(title: filterTitle(option), selected: sourceFilter == option) {
                        sourceFilter = option
                    }
                }
            }
            .padding(.horizontal, 1)
        }
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .foregroundColor(selected ? Color.themeCard : Color.themeText.opacity(0.7))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(selected ? Color.themeGreen : Color.themeCard))
                .overlay(
                    Capsule().stroke(selected ? Color.clear : Color.themeBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }

    /// 有数据、但这一档没数据：说清是「筛掉了」，并给一条退回去的路
    private var filteredEmpty: some View {
        VStack(spacing: 8) {
            Text(L10n.format("近 %@ 天没有「%@」的经验", "\(windowDays)", "\(filterTitle(sourceFilter))"))
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText.opacity(0.7))

            Button(L10n.string("看全部")) { sourceFilter = nil }
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeGreen)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: - 汇总

    private var summaryCard: some View {
        HStack(spacing: 12) {
            Text("🌱")
                .font(.system(size: 26))

            Text(summaryText)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)

            Spacer(minLength: 0)

            Text("Lv.\(exp.levelInfo.level)")
                .font(.system(.caption, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeGreen)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.themeGreen.opacity(0.14))
                .cornerRadius(8)
        }
        .cardSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("成长汇总"))
        .accessibilityValue(L10n.format("%@，当前等级 %@ 级", "\(summaryText)", "\(exp.levelInfo.level)"))
    }

    /// 筛了来源就把「什么来源」写进汇总，否则数字会莫名变小
    private var summaryText: String {
        guard sourceFilter != nil else { return L10n.format("近 %@ 天 · %@ exp", "\(windowDays)", "\(totalExp)") }
        return L10n.format("近 %@ 天 · %@ · %@ exp", "\(windowDays)", "\(filterTitle(sourceFilter))", "\(totalExp)")
    }

    // MARK: - 每天一张卡

    private func dayCard(_ group: DayGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(dayTitle(group.day))
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText.opacity(0.7))

                Spacer()

                Text("+\(group.total) exp")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeGreen)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(dayTitle(group.day))
            .accessibilityValue(L10n.format("共 %@ 经验", "\(group.total)"))

            ForEach(group.items) { record in
                row(record, day: group.day)
            }
        }
        .cardSurface()
    }

    private func row(_ record: ExpAwardRecord, day: Date) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon(for: record))
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color.themeGreen)
                .frame(width: 26, height: 26)
                .background(Color.themeBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(title(for: record))
                    .font(.system(.footnote, design: .rounded).weight(.medium))
                    .foregroundColor(Color.themeText)

                Text(timeText(record.at))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))
            }

            Spacer(minLength: 0)

            Text("+\(record.amount)")
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText.opacity(0.75))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.format("%@ %@，加 %@ 经验", "\(dayTitle(day))", "\(title(for: record))", "\(record.amount)"))
    }

    // MARK: - 空态

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("🥚")
                .font(.system(size: 48))

            Text(L10n.string("还没有经验记录"))
                .font(.system(.headline, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)

            Text(L10n.string("专注满 6 分钟，就会有第一笔经验。"))
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .padding(30)
    }

    // MARK: - 文案

    private struct DayGroup: Identifiable {
        let day: Date
        let items: [ExpAwardRecord]
        let total: Int
        var id: Date { day }
    }

    private func dayTitle(_ day: Date) -> String {
        if calendar.isDateInToday(day) { return L10n.string("今天") }
        if calendar.isDateInYesterday(day) { return L10n.string("昨天") }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = L10n.string("M 月 d 日")
        return f.string(from: day)
    }

    private func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    private func icon(for record: ExpAwardRecord) -> String {
        switch record.source {
        case .focus: return "timer"
        case .goal: return "checkmark.circle"
        case .review: return "book.closed"
        case .task: return "list.bullet"
        }
    }

    /// 账本条目 → 人话。尽量从幂等键里还原上下文（会话分钟数 / 复习轮次）。
    private func title(for record: ExpAwardRecord) -> String {
        switch record.source {
        case .focus:
            if let minutes = focusMinutes(fromKey: record.key) {
                return L10n.format("专注 %@ 分钟", "\(minutes)")
            }
            return L10n.string("专注")

        case .goal:
            return L10n.string("完成目标")

        case .review:
            if let round = reviewRound(fromKey: record.key) {
                return L10n.format("复习错题 · 第 %@ 轮", "\(round)")
            }
            return L10n.string("复习错题")

        case .task:
            return L10n.string("完成任务")
        }
    }

    /// key 形如 "focus:<uuid>"，用 uuid 回查会话的分钟数
    private func focusMinutes(fromKey key: String) -> Int? {
        let parts = key.split(separator: ":")
        guard parts.count == 2, let uuid = UUID(uuidString: String(parts[1])) else { return nil }
        return exp.database.sessions.first { $0.id == uuid }?.realMinutes
    }

    /// key 形如 "review:<uuid>:<round>"
    private func reviewRound(fromKey key: String) -> Int? {
        let parts = key.split(separator: ":")
        guard parts.count == 3 else { return nil }
        return Int(parts[2])
    }
}
