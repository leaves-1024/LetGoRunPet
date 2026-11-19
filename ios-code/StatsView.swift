//
//  StatsView.swift
//  LetGoRunPet
//
//  统计页（负责人：Leaves）
//  Swift Charts 真图表（iOS 16），数据来自 AppStore 的完成/专注记录。
//

import SwiftUI
import Charts

/// 一天的数据点（date 作为稳定 id，避免每次重算导致动画重置）
private struct DayValue: Identifiable {
    let date: Date
    let label: String
    let value: Double

    var id: Date { date }
}

struct StatsView: View {
    @EnvironmentObject var store: AppStore

    /// true = 作为「我的」页的一个分区嵌入（不画背景、不套 ScrollView、不画大标题）
    var embedded: Bool = false

    /// 入场生长动画开关（onAppear 后从 0 长到真实值）
    @State private var animateIn = false

    /// 点选的高亮日（点击柱子弹气泡，再点一次取消）
    @State private var selectedFocusDay: Date?
    @State private var selectedTaskDay: Date?

    private let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    /// 0 = 本周；-1 = 上一周；不允许翻到未来周
    @State private var weekOffset: Int = 0

    /// 图表形态：柱状 / 折线（同一个数据源，只换 mark）
    @AppStorage("statsChartStyle") private var chartStyleRaw: String = ChartStyle.bar.rawValue

    enum ChartStyle: String, CaseIterable {
        case bar, line
        var title: String { self == .bar ? "柱状" : "折线" }
    }

    private var chartStyle: ChartStyle {
        ChartStyle(rawValue: chartStyleRaw) ?? .bar
    }

    /// 周一为一周起点（香港习惯）
    private var weekCalendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    private var weekStart: Date {
        let today = Calendar.current.startOfDay(for: Date())
        let thisWeek = weekCalendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return weekCalendar.date(byAdding: .weekOfYear, value: weekOffset, to: thisWeek) ?? thisWeek
    }

    /// 周号（ISO 周）
    private var weekNumber: Int {
        weekCalendar.component(.weekOfYear, from: weekStart)
    }

    private var weekRangeText: String {
        let end = weekCalendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return "\(f.string(from: weekStart)) – \(f.string(from: end))"
    }

    /// 当前所选那一周的 7 天（周一 → 周日）
    private var weekDays: [Date] {
        (0..<7).compactMap { weekCalendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    /// 本周专注时长（分钟，来自 AppStore.focusSessions）
    private var focusData: [DayValue] {
        weekDays.map { day in
            DayValue(date: day,
                     label: weekdayLabel(for: day),
                     value: Double(store.focusMinutes(on: day)))
        }
    }

    /// 每日完成任务（个，今天含初始已完成项）
    private var taskData: [DayValue] {
        weekDays.map { day in
            DayValue(date: day,
                     label: weekdayLabel(for: day),
                     value: Double(store.completionCount(on: day)))
        }
    }

    var body: some View {
        if embedded {
            content
                .onAppear {
                    withAnimation(.easeOut(duration: 0.6)) { animateIn = true }
                }
        } else {
            ZStack {
                Color.themeBg
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    content
                        .padding(20)
                }
            }
            // 入场生长动画
            .onAppear {
                withAnimation(.easeOut(duration: 0.6)) {
                    animateIn = true
                }
            }
        }
    }

    /// 统计主体（「我的」页与独立 Tab 共用）
    private var content: some View {
        VStack(spacing: 16) {

                    // 顶部标题（只在独立 Tab 里显示）
                    if !embedded {
                        Text("统计")
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }

                    weekHeader

                    chartStylePicker

                    // 暖心总结：数据先说话
                    summaryCard

                    // 图表卡片 1：本周专注时长
                    chartCard(
                        title: "专注时长（分钟）",
                        emptyIcon: "🌱",
                        emptyHint: "还没有记录哦，快去专注吧～",
                        data: focusData,
                        selection: $selectedFocusDay,
                        bubbleText: { focusBubbleText(for: $0) }
                    )

                    // 图表卡片 2：每日完成任务数
                    chartCard(
                        title: "完成任务数（个）",
                        emptyIcon: "📚",
                        emptyHint: "还没有完成记录哦，勾选一个任务吧～",
                        data: taskData,
                        selection: $selectedTaskDay,
                        bubbleText: { taskBubbleText(for: $0) }
                    )

                    // 本周最佳数据
                    bestDataCard
        }
    }

    // MARK: - 周导航

    private var weekHeader: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { weekOffset -= 1 }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.themeText)
                    .frame(width: 32, height: 32)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.themeBorder, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("上一周")

            VStack(spacing: 2) {
                Text(weekOffset == 0 ? "本周" : "\(weekRangeText)")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Text("第 \(weekNumber) 周 · \(weekRangeText)")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))
            }
            .frame(maxWidth: .infinity)

            Button {
                withAnimation(.easeOut(duration: 0.2)) { weekOffset += 1 }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(weekOffset >= 0 ? Color.themeText.opacity(0.3) : Color.themeText)
                    .frame(width: 32, height: 32)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.themeBorder, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .disabled(weekOffset >= 0)
            .accessibilityLabel("下一周")
        }
        .padding(.horizontal, 4)
    }

    /// 柱 / 折切换：只影响呈现，不影响任何数值
    private var chartStylePicker: some View {
        HStack(spacing: 8) {
            Spacer()

            ForEach(ChartStyle.allCases, id: \.self) { style in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { chartStyleRaw = style.rawValue }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: style == .bar ? "chart.bar.fill" : "chart.xyaxis.line")
                            .font(.system(size: 11, weight: .semibold))
                        Text(style.title)
                            .font(.system(.caption, design: .rounded).weight(.semibold))
                    }
                    .foregroundColor(chartStyle == style ? Color.themeCard : Color.themeText.opacity(0.6))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(chartStyle == style ? Color.themeGreen : Color.themeCard)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.themeBorder, lineWidth: chartStyle == style ? 0 : 1.5)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: - 暖心总结

    private var weeklySummary: String {
        let total = Int(focusData.reduce(0) { $0 + $1.value })
        if total == 0 {
            return "这一周你和小跑还没有一起专注，去点亮第一根柱子吧～"
        }
        return "这一周你和小跑共同度过了 \(total) 分钟"
    }

    private var summaryCard: some View {
        HStack(spacing: 12) {
            Text("🐱")
                .font(.system(size: 32))

            Text(weeklySummary)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
        .shadow(color: Color.themeText.opacity(0.06), radius: 8, y: 4)
    }

    // MARK: - 图表卡片（Swift Charts）

    private func chartCard(title: String,
                           emptyIcon: String,
                           emptyHint: String,
                           data: [DayValue],
                           selection: Binding<Date?>,
                           bubbleText: @escaping (DayValue) -> String) -> some View {
        let maxValue = data.map { $0.value }.max() ?? 0
        let isEmpty = maxValue == 0
        let today = Calendar.current.startOfDay(for: Date())
        let selectedDate = selection.wrappedValue

        return VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            if isEmpty {
                // 全 0：不画一条直线，给一个可爱的空状态
                emptyState(icon: emptyIcon, hint: emptyHint)
            } else {
                Chart(data) { item in
                    if chartStyle == .line {
                        LineMark(
                            x: .value("星期", item.label),
                            y: .value("数值", animateIn ? item.value : 0)
                        )
                        .foregroundStyle(Color.themeGreen)
                        .interpolationMethod(.monotone)

                        PointMark(
                            x: .value("星期", item.label),
                            y: .value("数值", animateIn ? item.value : 0)
                        )
                        .foregroundStyle(Calendar.current.isDate(item.date, inSameDayAs: today)
                                         ? Color.themeYellow
                                         : Color.themeGreen)
                        .symbolSize(64)
                        .annotation(position: .top,
                                    alignment: bubbleAlignment(for: item, in: data),
                                    spacing: 6) {
                            if let selectedDate,
                               Calendar.current.isDate(selectedDate, inSameDayAs: item.date) {
                                valueBubble(text: bubbleText(item))
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                    } else {
                        BarMark(
                            x: .value("星期", item.label),
                            y: .value("数值", animateIn ? item.value : 0)
                        )
                        // 今天用暖黄突出，其余用草绿
                        .foregroundStyle(Calendar.current.isDate(item.date, inSameDayAs: today)
                                         ? Color.themeYellow
                                         : Color.themeGreen)
                        .cornerRadius(4)
                        // 点选后在该柱子上方弹气泡；首尾柱向内对齐，避免超出屏幕
                        .annotation(position: .top,
                                    alignment: bubbleAlignment(for: item, in: data),
                                    spacing: 6) {
                            if let selectedDate,
                               Calendar.current.isDate(selectedDate, inSameDayAs: item.date) {
                                valueBubble(text: bubbleText(item))
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                    }
                }
                // 顶部留出气泡空间，避免被裁掉
                .chartYScale(domain: 0...max(1, maxValue * 1.8))
                .frame(height: 190)
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        Rectangle()
                            .fill(Color.clear)
                            .contentShape(Rectangle())
                            .gesture(
                                SpatialTapGesture()
                                    .onEnded { value in
                                        selectDay(at: value.location,
                                                  geometry: geometry,
                                                  proxy: proxy,
                                                  data: data,
                                                  selection: selection)
                                    }
                            )
                    }
                }
            }
        }
        .padding(18)
        .background(Color.themeCard)
        .cornerRadius(24)
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    /// 首尾两根柱子的气泡向内收，避免贴边被裁
    private func bubbleAlignment(for item: DayValue, in data: [DayValue]) -> Alignment {
        guard let index = data.firstIndex(where: { $0.date == item.date }) else {
            return .center
        }
        if index <= 1 { return .leading }
        if index >= data.count - 2 { return .trailing }
        return .center
    }

    // MARK: - 点选气泡

    /// 把点击位置换算成第几天，再切换气泡；点击空白或同一根柱子则收起
    private func selectDay(at location: CGPoint,
                           geometry: GeometryProxy,
                           proxy: ChartProxy,
                           data: [DayValue],
                           selection: Binding<Date?>) {
        // iOS 16 的 plotAreaFrame 是 Anchor<CGRect>，需要用 GeometryProxy 解析
        let plotFrame = geometry[proxy.plotAreaFrame]
        guard plotFrame.width > 0, plotFrame.contains(location) else {
            return
        }

        let xInPlot = location.x - plotFrame.minX
        let tappedDay: DayValue?

        if let label = proxy.value(atX: xInPlot, as: String.self) {
            tappedDay = data.first { $0.label == label }
        } else {
            let ratio = min(max(xInPlot / plotFrame.width, 0), 0.999)
            tappedDay = data[min(data.count - 1, Int(ratio * CGFloat(data.count)))]
        }

        guard let tappedDay else { return }

        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            if let current = selection.wrappedValue,
               Calendar.current.isDate(current, inSameDayAs: tappedDay.date) {
                selection.wrappedValue = nil
            } else {
                selection.wrappedValue = tappedDay.date
            }
        }
    }

    private func valueBubble(text: String) -> some View {
        Text(text)
            .font(.system(.caption2, design: .rounded).weight(.semibold))
            .foregroundColor(Color.themeText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 170)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.themeCard)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.themeBorder, lineWidth: 1.5)
            )
            .shadow(color: Color.themeText.opacity(0.12), radius: 6, y: 3)
    }

    // MARK: - 情绪化文案

    private func focusBubbleText(for item: DayValue) -> String {
        let minutes = Int(item.value)

        guard minutes > 0 else {
            return "\(item.label)，那天你们休息了一下，小跑在窝里睡了个午觉"
        }

        let actions = [
            "在草地上打了个滚",
            "晒了会儿太阳",
            "数了数飘过去的云"
        ]
        let action = actions[minutes % actions.count]
        return "\(item.label)，你专注了 \(minutes) 分钟，小跑趁机\(action)"
    }

    private func taskBubbleText(for item: DayValue) -> String {
        let count = Int(item.value)

        guard count > 0 else {
            return "\(item.label)，那天没有完成任务，小跑也乖乖等你回来"
        }

        return "\(item.label)，你完成了 \(count) 个任务，小跑给你鼓掌！"
    }

    // MARK: - 空状态

    private func emptyState(icon: String, hint: String) -> some View {
        VStack(spacing: 10) {
            Text(icon)
                .font(.system(size: 46))

            Text(hint)
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.55))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
    }

    // MARK: - 本周最佳数据

    private var bestDataCard: some View {
        let totalMinutes = focusData.reduce(0) { $0 + $1.value }
        let bestDay = focusData.max { $0.value < $1.value }
        let hasFocus = totalMinutes > 0

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("这一周最佳数据")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Spacer()

                Text(weekOffset == 0 ? "本周" : "该周")
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))
            }

            if hasFocus, let bestDay {
                HStack(spacing: 12) {
                    statTile(icon: "🏆",
                             title: "专注最多的一天",
                             value: bestDay.label,
                             detail: "\(Int(bestDay.value)) 分钟")

                    statTile(icon: "⏱️",
                             title: "累计专注",
                             value: formattedTotal(totalMinutes),
                             detail: "近 7 天合计")
                }
            } else {
                HStack(spacing: 10) {
                    Text("🌱")
                        .font(.system(size: 24))

                    Text("这周还没有专注记录，点亮第一根柱子吧～")
                        .font(.system(.footnote, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.6))
                }
                .padding(.vertical, 6)
            }
        }
        .padding(18)
        .background(Color.themeCard)
        .cornerRadius(24)
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    private func statTile(icon: String, title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(icon)
                .font(.system(size: 22))

            Text(title)
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))

            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeGreen)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(detail)
                .font(.system(.caption2, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.themeBg.opacity(0.7))
        .cornerRadius(16)
    }

    /// 分钟数转成「X.X 小时」或「X 分钟」
    private func formattedTotal(_ minutes: Double) -> String {
        if minutes >= 60 {
            return String(format: "%.1f 小时", minutes / 60)
        }
        return "\(Int(minutes)) 分钟"
    }

    // MARK: - 星期文案

    private func weekdayLabel(for date: Date) -> String {
        let index = Calendar.current.component(.weekday, from: date) - 1
        return weekdayNames[max(0, min(index, weekdayNames.count - 1))]
    }
}

struct StatsView_Previews: PreviewProvider {
    static var previews: some View {
        StatsView()
            .environmentObject(AppStore())
    }
}
