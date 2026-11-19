//
//  HeatmapView.swift
//  LetGoRunPet
//
//  近 12 周专注热力图（一格 = 一天，7 行 × ≤12 列）。
//  顶部是「黄金时段」洞察：把同一批会话按开始小时聚合，回答"我什么时候最专注"。
//
//  为什么不是 7×24 的 168 格：手机竖屏太挤、冷启动大半空白；
//  打卡感来自「连续」，作息分析交给洞察卡与 24 小时分布条。
//

import SwiftUI

struct HeatmapView: View {
    @ObservedObject var exp = ExpStore.shared

    /// 最多往回看 12 周，最少铺 4 列（避免上线首周只有一两列像坏了）
    private let maxWeeks = 12
    private let minWeeks = 4

    @State private var selectedDay: Date?

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }

    private var today: Date { calendar.startOfDay(for: Date()) }

    private var firstRecordDate: Date? {
        exp.database.sessions
            .filter { $0.kind == .focus }
            .map(\.startedAt)
            .min()
            .map { calendar.startOfDay(for: $0) }
    }

    private func weekStart(of date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
    }

    private var currentWeekStart: Date { weekStart(of: today) }

    private var weekCount: Int {
        guard let firstRecordDate else { return minWeeks }
        let firstWeek = weekStart(of: firstRecordDate)
        let diff = calendar.dateComponents([.weekOfYear], from: firstWeek, to: currentWeekStart).weekOfYear ?? 0
        return min(maxWeeks, max(minWeeks, diff + 1))
    }

    private var windowStart: Date {
        calendar.date(byAdding: .weekOfYear, value: -(weekCount - 1), to: currentWeekStart) ?? currentWeekStart
    }

    /// 列 = 周；每列 7 个位置，周一到周日；未来日期为 nil
    private var columns: [[Date?]] {
        (0..<weekCount).map { column in
            (0..<7).map { row in
                guard let day = calendar.date(byAdding: .day, value: column * 7 + row, to: windowStart),
                      day <= today else { return nil }
                return day
            }
        }
    }

    /// 一次渲染只算一遍：当天分钟数 + 分位阈值（避免每个格子都重扫全部会话）
    private struct GridData {
        let values: [Date: Int]
        /// 非零日的分钟数，升序；用于分位数分箱
        let sortedNonZero: [Int]

        func level(for minutes: Int) -> Int {
            guard minutes > 0 else { return 0 }
            guard sortedNonZero.count >= 5 else {
                // 样本太少时分位数没有意义，改用绝对阈值（避免 20 分钟就判成最深色）
                if minutes < 16 { return 1 }
                if minutes < 46 { return 2 }
                if minutes < 91 { return 3 }
                return 4
            }
            func percentile(_ p: Double) -> Double {
                let index = Int((Double(sortedNonZero.count - 1) * p).rounded())
                return Double(sortedNonZero[max(0, min(sortedNonZero.count - 1, index))])
            }
            let v = Double(minutes)
            if v <= percentile(0.25) { return 1 }
            if v <= percentile(0.5) { return 2 }
            if v <= percentile(0.75) { return 3 }
            return 4
        }
    }

    private var gridData: GridData {
        var values: [Date: Int] = [:]
        for column in columns {
            for day in column.compactMap({ $0 }) {
                values[day] = exp.focusMinutes(on: day)
            }
        }
        return GridData(values: values, sortedNonZero: values.values.filter { $0 > 0 }.sorted())
    }

    var body: some View {
        let data = gridData

        return VStack(alignment: .leading, spacing: 14) {
            header
            insightCard
            grid(data)
            legend
            footer
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
        .sheet(item: selectedDayBinding) { day in
            dayDetail(day)
        }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("专注热力图")
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Spacer()

            Text("近 \(weekCount) 周")
                .font(.system(.caption2, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.5))
        }
    }

    // MARK: - 洞察卡

    private var insightCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(insightText)
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)
                .fixedSize(horizontal: false, vertical: true)

            miniHourStrip
        }
        .padding(12)
        .background(Color.themeBg)
        .cornerRadius(14)
    }

    /// 24 小时分布（窗口内所有专注会话，按开始小时累加）
    private var hourMinutes: [Int] {
        var hours = [Int](repeating: 0, count: 24)
        let start = windowStart
        for session in exp.database.sessions where session.kind == .focus && session.startedAt >= start {
            let hour = calendar.component(.hour, from: session.startedAt)
            hours[max(0, min(23, hour))] += session.realMinutes
        }
        return hours
    }

    private var insightText: String {
        let hours = hourMinutes
        let total = hours.reduce(0, +)
        let activeDays = gridData.sortedNonZero.count

        guard total > 0 else {
            return "还没有专注记录，先专注 6 分钟试试"
        }
        guard activeDays >= 3 else {
            return "再记录几天，就能看出你的专注节奏"
        }

        let hhmm: (Int) -> String = { String(format: "%02d:00", $0) }

        // A. 连续 2–3 小时合计 ≥ 30% → 黄金时段
        var bestWindow: (start: Int, percent: Double)?
        for width in [3, 2] {
            for start in 0...(24 - width) {
                let sum = hours[start..<(start + width)].reduce(0, +)
                let percent = Double(sum) / Double(total)
                if percent >= 0.30 && (bestWindow == nil || percent > bestWindow!.percent) {
                    bestWindow = (start, percent)
                }
            }
            if bestWindow != nil { break }
        }

        // B. 单小时 ≥ 20%
        var bestHour: (hour: Int, percent: Double)?
        for hour in 0..<24 {
            let percent = Double(hours[hour]) / Double(total)
            if percent >= 0.20 && (bestHour == nil || percent > bestHour!.percent) {
                bestHour = (hour, percent)
            }
        }

        // C. 深夜占比
        let night = Double(hours[22] + hours[23] + hours[0...4].reduce(0, +)) / Double(total)

        var text: String
        if let window = bestWindow {
            text = "你的黄金时段是 \(hhmm(window.start))–\(hhmm(window.start + 2))，占全部专注 \(Int((window.percent * 100).rounded()))%"
        } else if let hour = bestHour {
            text = "你有 \(Int((hour.percent * 100).rounded()))% 的专注发生在 \(hhmm(hour.hour))"
        } else {
            text = "你的专注分布在一天里比较均匀"
        }

        if night >= 0.25 {
            text += "。深夜专注占比偏高，试着把最需要脑力的任务挪到上午。"
        }
        return text
    }

    /// 24 小时迷你分布条，主峰高亮
    private var miniHourStrip: some View {
        let hours = hourMinutes
        let peak = hours.max() ?? 0

        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<24, id: \.self) { hour in
                let ratio = peak > 0 ? Double(hours[hour]) / Double(peak) : 0
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(hours[hour] == peak && peak > 0
                          ? Color.themeGreen
                          : Color.themeGreen.opacity(0.25 + 0.6 * ratio))
                    .frame(height: max(2, 26 * ratio))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 28, alignment: .bottom)
        .accessibilityLabel("24 小时专注分布")
    }

    // MARK: - 格子矩阵

    private func grid(_ data: GridData) -> some View {
        HStack(alignment: .top, spacing: 4) {
            // 星期标签
            VStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { row in
                    Text(weekdayLabels[row])
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.45))
                        .frame(width: 12, height: cellSize - 4)
                }
            }

            // 周列
            HStack(spacing: 3) {
                ForEach(columns.indices, id: \.self) { index in
                    let column = columns[index]
                    VStack(spacing: 3) {
                        monthText(for: column)

                        ForEach(0..<7, id: \.self) { row in
                            cell(column[row], data)
                        }
                    }
                }
            }
        }
    }

    private var cellSize: CGFloat { 18 }

    private var weekdayLabels: [String] { ["一", "二", "三", "四", "五", "六", "日"] }

    /// 每个月的第一列上方标一次月份
    @ViewBuilder
    private func monthText(for column: [Date?]) -> some View {
        if let firstDay = column.first ?? nil,
           calendar.component(.day, from: firstDay) <= 7 {
            Text("\(calendar.component(.month, from: firstDay))月")
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.45))
                .frame(width: cellSize, height: 12, alignment: .leading)
        } else {
            Color.clear
                .frame(width: cellSize, height: 12)
        }
    }

    @ViewBuilder
    private func cell(_ day: Date?, _ data: GridData) -> some View {
        if let day {
            let minutes = data.values[day] ?? 0
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(color(for: minutes, level: data.level(for: minutes)))
                .frame(width: cellSize, height: cellSize)
                .onTapGesture { selectedDay = day }
                .accessibilityLabel("\(dayText(day))，专注 \(minutes) 分钟")
        } else {
            // 未来日期：虚线空框，和"没有记录"明确区分
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color.themeBorder.opacity(0.5),
                              style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                .frame(width: cellSize, height: cellSize)
        }
    }

    // MARK: - 色阶（分位数 5 档，样本不足时退回绝对阈值）

    private func color(for minutes: Int, level: Int) -> Color {
        guard minutes > 0 else { return Color.themeBorder.opacity(0.28) }
        switch level {
        case 1: return Color.themeGreen.opacity(0.28)
        case 2: return Color.themeGreen.opacity(0.48)
        case 3: return Color.themeGreen.opacity(0.72)
        default: return Color.themeGreen
        }
    }

    private var legend: some View {
        HStack(spacing: 6) {
            Text("少")
                .font(.system(size: 9, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.45))

            ForEach(0..<5, id: \.self) { level in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(level == 0 ? Color.themeBorder.opacity(0.28) : colorForLevel(level))
                    .frame(width: 12, height: 12)
            }

            Text("多")
                .font(.system(size: 9, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.45))

            Spacer()

            Text("每格 = 一天")
                .font(.system(size: 9, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.4))
        }
    }

    private func colorForLevel(_ level: Int) -> Color {
        switch level {
        case 1: return Color.themeGreen.opacity(0.28)
        case 2: return Color.themeGreen.opacity(0.48)
        case 3: return Color.themeGreen.opacity(0.72)
        default: return Color.themeGreen
        }
    }

    private var footer: some View {
        Text(footerText)
            .font(.system(size: 9, design: .rounded))
            .foregroundColor(Color.themeText.opacity(0.4))
    }

    private var footerText: String {
        guard let firstRecordDate else {
            return "还没有记录；从今天开始累积"
        }
        let f = DateFormatter()
        f.dateFormat = "yyyy 年 M 月 d 日"
        return "数据从 \(f.string(from: firstRecordDate)) 开始累积"
    }

    // MARK: - 某天明细

    private var selectedDayBinding: Binding<HeatmapDay?> {
        Binding(get: { selectedDay.map { HeatmapDay(day: $0) } },
                set: { if $0 == nil { selectedDay = nil } })
    }

    private func dayDetail(_ item: HeatmapDay) -> some View {
        let day = item.day
        let sessions = exp.sessions(on: day)
        let goals = exp.completedGoalCount(on: day)

        return NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(dayText(day))
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)

                        HStack(spacing: 10) {
                            detailTile("专注", "\(exp.focusMinutes(on: day))", "分钟")
                            detailTile("完成目标", "\(goals)", "个")
                            detailTile("获得经验", "\(exp.expEarned(on: day))", "exp")
                        }

                        if sessions.isEmpty {
                            Text("这一天没有专注记录")
                                .font(.system(.footnote, design: .rounded))
                                .foregroundColor(Color.themeText.opacity(0.6))
                                .padding(.top, 6)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(sessions) { session in
                                    HStack {
                                        Text(timeText(session.startedAt))
                                            .font(.system(.footnote, design: .rounded).weight(.semibold))
                                            .foregroundColor(Color.themeText)

                                        Text("专注 \(session.realMinutes) 分钟")
                                            .font(.system(.caption, design: .rounded))
                                            .foregroundColor(Color.themeText.opacity(0.7))

                                        Spacer()

                                        if session.expAwarded > 0 {
                                            Text("+\(session.expAwarded)")
                                                .font(.system(.caption, design: .rounded).weight(.bold))
                                                .foregroundColor(Color.themeGreen)
                                        }
                                    }
                                    .padding(12)
                                    .background(Color.themeCard)
                                    .cornerRadius(12)
                                }
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("当天明细")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { selectedDay = nil }
                        .tint(Color.themeGreen)
                }
            }
        }
    }

    private func detailTile(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.55))
            Text("\(value) \(unit)")
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.themeCard)
        .cornerRadius(12)
    }

    // MARK: - 辅助

    private func dayText(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = "M 月 d 日 EEEE"
        return f.string(from: day)
    }

    private func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

/// sheet(item:) 需要一个 Identifiable 包装
struct HeatmapDay: Identifiable {
    let day: Date
    var id: Date { day }
}
