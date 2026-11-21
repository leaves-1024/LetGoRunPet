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

    private var startDate: Date {
        calendar.date(byAdding: .day, value: -(windowDays - 1),
                      to: calendar.startOfDay(for: Date())) ?? Date()
    }

    /// 窗口内的账本，按天分组、天内按时间倒序
    private var groups: [DayGroup] {
        let records = exp.database.ledger.filter { $0.at >= startDate }

        let byDay = Dictionary(grouping: records) { calendar.startOfDay(for: $0.at) }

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

                if groups.isEmpty {
                    emptyState
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 16) {
                            summaryCard

                            ForEach(groups) { group in
                                dayCard(group)
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle("成长日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
        }
    }

    // MARK: - 汇总

    private var summaryCard: some View {
        HStack(spacing: 12) {
            Text("🌱")
                .font(.system(size: 26))

            Text("近 \(windowDays) 天 · \(totalExp) exp")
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
        .accessibilityLabel("成长汇总")
        .accessibilityValue("近 \(windowDays) 天共 \(totalExp) 经验，当前等级 \(exp.levelInfo.level) 级")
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
            .accessibilityValue("共 \(group.total) 经验")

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
        .accessibilityLabel("\(dayTitle(day)) \(title(for: record))，加 \(record.amount) 经验")
    }

    // MARK: - 空态

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("🥚")
                .font(.system(size: 48))

            Text("还没有经验记录")
                .font(.system(.headline, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)

            Text("专注满 6 分钟，就会有第一笔经验。")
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
        if calendar.isDateInToday(day) { return "今天" }
        if calendar.isDateInYesterday(day) { return "昨天" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = "M 月 d 日"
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
                return "专注 \(minutes) 分钟"
            }
            return "专注"

        case .goal:
            return "完成目标"

        case .review:
            if let round = reviewRound(fromKey: record.key) {
                return "复习错题 · 第 \(round) 轮"
            }
            return "复习错题"

        case .task:
            return "完成任务"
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
