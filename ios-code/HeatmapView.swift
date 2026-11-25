//
//  HeatmapView.swift
//  LetGoRunPet
//
//  近 16 周专注热力图（一格 = 一天，7 行 × 16 列，GitHub 个人页同款密度）。
//  顶部那句灰字是「黄金时段」洞察：把同一批会话按开始小时聚合，回答"我什么时候最专注"。
//
//  为什么不是 7×24 的 168 格：手机竖屏太挤、冷启动大半空白；
//  打卡感来自「连续」，作息分析交给洞察卡与 24 小时分布条。
//
//  文案约束（2026-11 减法）：
//  - 格子的语义靠布局说明：左侧星期标签 + 顶部月份，不再写「每格 = 一天」
//  - 洞察只说一句事实（黄金时段 / 最常专注的小时 / 均匀），不追加建议
//  - 窗口范围靠月份标签自证，不再写「近 N 周」「数据从 … 开始累积」
//

import SwiftUI

struct HeatmapView: View {
    @ObservedObject var exp = ExpStore.shared

    /// 一屏铺满 16 周（≈4 个月）：格子小了，整块刚好填满一张卡
    private let weekCount = 16

    /// 往回翻了几屏。0 = 最近 16 周，1 = 再往前 16 周，依此类推。
    @State private var pageOffset = 0

    @State private var selectedDay: Date?

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }

    private var today: Date { calendar.startOfDay(for: Date()) }

    private func weekStart(of date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
    }

    private var currentWeekStart: Date { weekStart(of: today) }

    private var windowStart: Date {
        let weeksBack = weekCount - 1 + pageOffset * weekCount
        return calendar.date(byAdding: .weekOfYear, value: -weeksBack, to: currentWeekStart) ?? currentWeekStart
    }

    /// 最远能翻几屏：按最早一条记录算，没有记录就不给翻（免得翻进空历史）
    private var maxPageOffset: Int {
        guard let earliest = exp.database.sessions.map(\.startedAt).min() else { return 0 }
        let weeks = calendar.dateComponents([.weekOfYear],
                                            from: weekStart(of: earliest),
                                            to: currentWeekStart).weekOfYear ?? 0
        return max(0, weeks / weekCount)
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

        return VStack(alignment: .leading, spacing: 12) {
            header
            grid(data)
                // 必须 simultaneousGesture：普通 .gesture 会把这个子视图的纵向拖动也吃掉，
                // 手指落在卡片上就滚不动页面了。翻页那一侧已经用 |dx|>|dy| 挡掉纵向手势。
                .simultaneousGesture(pageGesture)
            legend
        }
        .softCard(cornerRadius: 24)
        .onChange(of: maxPageOffset) { newValue in
            // 数据被清空 / 变少时，别把用户留在翻不回去的空屏上
            if pageOffset > newValue { pageOffset = newValue }
        }
        .sheet(item: selectedDayBinding) { day in
            dayDetail(day)
        }
    }

    // MARK: - 头部（标题 + 一句灰字副标题）

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(L10n.string("专注热力图"))
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer(minLength: 0)

                // 只有往回翻得动的时候才出现箭头：没有更早的数据就别放个按不动的钮
                if maxPageOffset > 0 {
                    pageButton(systemName: "chevron.left",
                               label: L10n.format("看更早的 %@ 周", "\(weekCount)"),
                               enabled: pageOffset < maxPageOffset,
                               action: { goEarlier() })
                    pageButton(systemName: "chevron.right",
                               label: L10n.format("看更近的 %@ 周", "\(weekCount)"),
                               enabled: pageOffset > 0,
                               action: { goLater() })
                }
            }

            Text(subtitleText)
                .font(.system(size: 12, design: .rounded))
                .foregroundColor(Color.themeTextQuaternary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func pageButton(systemName: String,
                            label: String,
                            enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(enabled ? Color.themeTextSecondary : Color.themeTextQuaternary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.themeBg))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func goEarlier() {
        guard pageOffset < maxPageOffset else { return }
        pageOffset += 1
    }

    private func goLater() {
        guard pageOffset > 0 else { return }
        pageOffset -= 1
    }

    /// 左右滑：左滑看更早，右滑看更近。纵向滑动交给外层 ScrollView，不抢。
    private var pageGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height),
                      abs(value.translation.width) > 40 else { return }
                if value.translation.width < 0 {
                    goEarlier()
                } else {
                    goLater()
                }
            }
    }

    /// 有数据就说一句事实，没数据就说怎么亮格
    private var subtitleText: String { insightText }

    /// 24 小时分布（窗口内所有专注会话，按开始小时累加）
    private var hourMinutes: [Int] {
        var hours = [Int](repeating: 0, count: 24)
        let start = windowStart
        // 必须有上界：翻到更早的屏时，只有下界会把最近 16 周的数据也算进来，
        // 于是网格全灰却还报「黄金时段」，而「这段时间没有专注记录」永远出不来。
        let end = calendar.date(byAdding: .weekOfYear, value: weekCount, to: start) ?? .distantFuture
        for session in exp.database.sessions
        where session.kind == .focus && session.startedAt >= start && session.startedAt < end {
            let hour = calendar.component(.hour, from: session.startedAt)
            hours[max(0, min(23, hour))] += session.realMinutes
        }
        return hours
    }

    /// 一句事实，不追加建议：深夜占比、该挪到上午这类话由人自己判断
    private var insightText: String {
        let hours = hourMinutes
        let total = hours.reduce(0, +)
        let activeDays = gridData.sortedNonZero.count

        guard total > 0 else {
            // 翻到更早的屏里没记录，别说成「还没有专注记录」——那是在说全 App 没数据
            return pageOffset > 0 ? L10n.string("这段时间没有专注记录") : L10n.string("还没有专注记录，专注满 6 分钟就会亮一格")
        }
        guard activeDays >= 3 else {
            return L10n.string("再攒几天，才看得出你的专注节奏")
        }

        // A. 连续 2–3 小时合计 ≥ 30% → 黄金时段
        var bestWindow: (start: Int, width: Int, percent: Double)?
        for width in [3, 2] {
            for start in 0...(24 - width) {
                let sum = hours[start..<(start + width)].reduce(0, +)
                let percent = Double(sum) / Double(total)
                if percent >= 0.30 && (bestWindow == nil || percent > bestWindow!.percent) {
                    bestWindow = (start, width, percent)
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

        if let window = bestWindow {
            // 窗口是 start 起连续 width 小时，所以最后一小时是 start+width-1
            return L10n.format("黄金时段 %@–%@ 点 · 占 %@%", "\(window.start)", "\(window.start + window.width - 1)", "\(Int((window.percent * 100).rounded()))")
        } else if let hour = bestHour {
            return L10n.format("%@ 点最常专注 · 占 %@%", "\(hour.hour)", "\(Int((hour.percent * 100).rounded()))")
        } else {
            return L10n.string("专注分布比较均匀")
        }
    }

    // MARK: - 格子矩阵（GitHub 风：左对齐、小格、月份只在换月那列标）

    private func grid(_ data: GridData) -> some View {
        HStack(alignment: .top, spacing: 6) {
            // 星期标签只标 一 / 三 / 五 / 日，七行全标会挤成一列小字
            VStack(spacing: gridSpacing) {
                Color.clear
                    .frame(width: weekdayLabelWidth, height: monthRowHeight)

                ForEach(0..<7, id: \.self) { row in
                    Text(weekdayLabels[row])
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(Color.themeTextQuaternary)
                        .frame(width: weekdayLabelWidth, height: cellSize)
                        // 汉字字形中心比框中心低一点，上移 1pt 才和格子对得上
                        .offset(y: -1)
                }
            }
            .accessibilityHidden(true)

            // 周列
            HStack(spacing: gridSpacing) {
                ForEach(columns.indices, id: \.self) { index in
                    let column = columns[index]
                    VStack(spacing: gridSpacing) {
                        monthText(for: index)

                        ForEach(0..<7, id: \.self) { row in
                            cell(column[row], data)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var cellSize: CGFloat { 13 }
    private var gridSpacing: CGFloat { 3.5 }
    private var monthRowHeight: CGFloat { 14 }
    private var weekdayLabelWidth: CGFloat { 14 }

    /// 只标 一 / 三 / 五 / 日，其余留空
    private var weekdayLabels: [String] { [L10n.string("一"), "", L10n.string("三"), "", L10n.string("五"), "", L10n.string("日")] }

    /// 换月的那一列标月份；两列挨太近就跳过前一个，避免「11月12月」叠在一起
    private var monthMarks: [Int: Int] {
        var marks: [Int: Int] = [:]
        var lastIndex = -99
        for (index, column) in columns.enumerated() {
            guard let firstDay = column.first ?? nil else { continue }
            let startsMonth = calendar.component(.day, from: firstDay) <= 7
            guard (index == 0 || startsMonth), index - lastIndex >= 3 else { continue }
            marks[index] = calendar.component(.month, from: firstDay)
            lastIndex = index
        }
        return marks
    }

    @ViewBuilder
    private func monthText(for index: Int) -> some View {
        if let month = monthMarks[index] {
            Text(L10n.format("%@月", "\(month)"))
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundColor(Color.themeTextTertiary)
                // 先 fixedSize 再定宽：列宽仍按格子走，文字不被截成「1…」
                .fixedSize()
                .frame(width: cellSize, alignment: .leading)
                .frame(height: monthRowHeight)
                .accessibilityHidden(true)
        } else {
            Color.clear
                .frame(width: cellSize, height: monthRowHeight)
        }
    }

    @ViewBuilder
    private func cell(_ day: Date?, _ data: GridData) -> some View {
        if let day {
            let minutes = data.values[day] ?? 0
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(color(for: minutes, level: data.level(for: minutes)))
                .frame(width: cellSize, height: cellSize)
                .onTapGesture { selectedDay = day }
                .accessibilityElement()
                .accessibilityLabel(dayText(day))
                .accessibilityValue(minutes > 0 ? L10n.format("专注 %@ 分钟", "\(minutes)") : L10n.string("没有专注记录"))
                .accessibilityHint(L10n.string("双击查看当天明细"))
                .accessibilityAddTraits(.isButton)
        } else {
            // 未来日期：留空。虚线空框会把整块看出「线框原型」，而且和空格子分不清
            Color.clear
                .frame(width: cellSize, height: cellSize)
                .accessibilityHidden(true)
        }
    }

    // MARK: - 色阶（分位数 5 档，样本不足时退回绝对阈值）

    private func color(for minutes: Int, level: Int) -> Color {
        guard minutes > 0 else { return Color.themeHeatmapEmpty }
        return colorForLevel(level)
    }

    /// 只留 4 档绿色：灰色那格代表"没记录"，不参与渐变，避免和"很少"混在一起
    private var legend: some View {
        HStack(spacing: 4) {
            Spacer(minLength: 0)

            Text(L10n.string("少"))
                .font(.system(size: 10, design: .rounded))
                .foregroundColor(Color.themeTextQuaternary)

            ForEach(1..<5, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(colorForLevel(level))
                    .frame(width: 10, height: 10)
            }

            Text(L10n.string("多"))
                .font(.system(size: 10, design: .rounded))
                .foregroundColor(Color.themeTextQuaternary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("热力图图例"))
        .accessibilityValue(L10n.string("从少到多，颜色越深专注时间越长"))
    }

    private func colorForLevel(_ level: Int) -> Color {
        switch level {
        case 1: return Color.themeGreen.opacity(0.28)
        case 2: return Color.themeGreen.opacity(0.48)
        case 3: return Color.themeGreen.opacity(0.72)
        default: return Color.themeGreen
        }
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
                        HStack(spacing: 10) {
                            detailTile(L10n.string("专注"), "\(exp.focusMinutes(on: day))", L10n.string("分钟"))
                            detailTile(L10n.string("完成目标"), "\(goals)", L10n.string("个"))
                            detailTile(L10n.string("获得经验"), "\(exp.expEarned(on: day))", "exp")
                        }

                        // 没有记录时不再写一句「这一天没有专注记录」：三个 0 已经说明
                        VStack(spacing: 10) {
                            ForEach(sessions) { session in
                                HStack {
                                    Text(timeText(session.startedAt))
                                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                                        .foregroundColor(Color.themeText)

                                    Text(L10n.format("%@ 分钟", "\(session.realMinutes)"))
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
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(sessionLabel(session))
                            }
                        }
                    }
                    .padding(20)
                }
            }
            // 日期当标题：以前标题固定在「当天明细」，下面还要再写一遍日期
            .navigationTitle(dayText(day))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("完成")) { selectedDay = nil }
                        .tint(Color.themeGreen)
                }
            }
        }
    }

    private func detailTile(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, design: .rounded))
                .foregroundColor(Color.themeTextSecondary)
            Text("\(value) \(unit)")
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 10, cornerRadius: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value) \(unit)")
    }

    // MARK: - 辅助

    /// 一条会话读成一句：14:30 专注 25 分钟，加 24 经验
    private func sessionLabel(_ session: FocusSessionRecord) -> String {
        let base = L10n.format("%@ 专注 %@ 分钟", "\(timeText(session.startedAt))", "\(session.realMinutes)")
        return session.expAwarded > 0 ? base + L10n.format("，加 %@ 经验", "\(session.expAwarded)") : base
    }

    private func dayText(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = L10n.string("M 月 d 日 EEEE")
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
