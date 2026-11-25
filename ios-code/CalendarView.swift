//
//  CalendarView.swift
//  LetGoRunPet
//
//  Scope: Today upgrade from the redesign PDF — a month calendar plus a 24-hour
//  timeline for the selected day, presented as a sheet. Read-only over
//  GoalStorage: no new persistence, no model changes, no asset changes.
//  Tapping a timeline block pushes the existing FocusView.
//

import SwiftUI
import Foundation
import Combine

struct CalendarHubView: View {

    // MARK: - State

    @Environment(\.dismiss) private var dismiss

    @State private var goals: [Goal] = GoalStorage.load()
    @State private var visibleMonth: Date = Date()
    @State private var selectedDay: Date = Date()

    // MARK: - Layout

    private enum Metrics {
        static let hourHeight: CGFloat = 54
        static let totalHeight: CGFloat = 1296          // 24 * 54
        static let labelWidth: CGFloat = 44
        static let trackGap: CGFloat = 6
    }

    private struct Slot: Identifiable {
        let goal: Goal
        let startMinute: Int
        let endMinute: Int
        let lane: Int
        let laneCount: Int
        let isConflicting: Bool

        var id: UUID { goal.id }
    }

    private struct DayLayout {
        let slots: [Slot]
        let conflictCount: Int
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ZStack {
                    Color.themeBg
                        .ignoresSafeArea()

                    page(width: geo.size.width, isLandscape: geo.size.width > geo.size.height)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Goal.self) { goal in
                // 一定要帶 goalID：Focus 結算會把它寫進 FocusSessionRecord，
                // 少了它，從行事曆開始的專注就不會掛到目標上。
                FocusView(goal: goal, goalID: goal.id)
            }
        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .goalsDidChange)) { _ in
            reload()
        }
    }

    // MARK: - Page

    @ViewBuilder
    private func page(width: CGFloat, isLandscape: Bool) -> some View {
        if isLandscape {
            HStack(alignment: .top, spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    monthSection(containerWidth: max(width * 0.5 - 32, 220))
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 24)
                }

                Rectangle()
                    .fill(Color.themeBorder.opacity(0.55))
                    .frame(width: 1)
                    .padding(.vertical, 12)

                ScrollView(.vertical, showsIndicators: false) {
                    daySection
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 28)
                }
            }
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    monthSection(containerWidth: max(width - 32, 200))
                    daySection
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
        }
    }

    // MARK: - Month

    private func monthSection(containerWidth: CGFloat) -> some View {
        let counts = goalCountsByDay
        let spacing: CGFloat = 6
        // 格子實際可用寬度 = 容器扣掉內層 10+10 的水平 padding，否則算出來的高會偏大。
        let gridWidth = max(containerWidth - 20, 160)
        let cellHeight = min(max((gridWidth - spacing * 6) / 7, 30), 44)

        return VStack(alignment: .leading, spacing: 12) {
            monthHeader

            VStack(spacing: 6) {
                weekdayHeader(spacing: spacing)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: 7),
                    spacing: spacing
                ) {
                    ForEach(monthDays, id: \.self) { day in
                        dayCell(day, height: cellHeight, counts: counts)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.themeCard)
            )
        }
    }

    private var monthHeader: some View {
        HStack(spacing: 8) {
            Text(visibleMonth, format: .dateTime.month(.wide).year())
                .font(.display(20))
                .foregroundColor(.themeText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 4)

            monthStepButton(systemName: "chevron.left", label: t(L10n.string("上個月"), "Previous month"), delta: -1)
            monthStepButton(systemName: "chevron.right", label: t(L10n.string("下個月"), "Next month"), delta: 1)

            Button {
                dismiss()
            } label: {
                Text(t(L10n.string("完成"), "Done"))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.themeGreen)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.themeGreen.opacity(0.1))
                    .cornerRadius(9)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(t(L10n.string("關閉行事曆"), "Close calendar")))
        }
    }

    private func monthStepButton(systemName: String, label: String, delta: Int) -> some View {
        Button {
            shiftMonth(by: delta)
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.themeGreen)
                .frame(width: 30, height: 30)
                .background(Color.themeCard)
                .clipShape(Circle())
                .overlay(
                    Circle().stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private func weekdayHeader(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(0..<7, id: \.self) { index in
                Text(CalendarHubView.weekdaySymbols[index])
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.themeText.opacity(0.38))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func dayCell(_ day: Date, height: CGFloat, counts: [Date: Int]) -> some View {
        let calendar = CalendarHubView.mondayFirst
        let inMonth = calendar.isDate(day, equalTo: visibleMonth, toGranularity: .month)
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
        let isToday = calendar.isDateInToday(day)
        let goalCount = counts[CalendarHubView.dayStart(day)] ?? 0

        let numberColor: Color
        if isSelected {
            numberColor = Color.themeCream
        } else if goalCount > 0 {
            numberColor = Color.themeText
        } else {
            numberColor = Color.themeText.opacity(0.7)
        }

        return Button {
            select(day)
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: 13, weight: isToday ? .heavy : .medium, design: .rounded))
                    .foregroundColor(numberColor)

                Circle()
                    .fill(isSelected ? Color.themeCream : Color.themeGreen)
                    .frame(width: 4, height: 4)
                    .opacity(goalCount > 0 ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Color.themeGreen : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        Color.themeGreen.opacity(isToday && !isSelected ? 0.85 : 0),
                        lineWidth: 1.2
                    )
            )
            .opacity(inMonth ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(dayAccessibilityLabel(day, goalCount: goalCount)))
    }

    // MARK: - Day timeline section

    private var daySection: some View {
        let items = goalsForDay(selectedDay)
        let layout = dayLayout(for: items)

        return VStack(alignment: .leading, spacing: 10) {
            Text(selectedDay, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.themeText)

            if layout.conflictCount > 0 {
                conflictNotice(count: layout.conflictCount)
            }

            if items.isEmpty {
                emptyStateView
            } else {
                GeometryReader { proxy in
                    timelineCanvas(width: proxy.size.width, layout: layout)
                }
                .frame(height: Metrics.totalHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func conflictNotice(count: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .bold))

            Text(t(L10n.format("%@ 個時段衝突", "\(count)"), "\(count) schedule clashes"))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
        }
        .foregroundColor(.themeCoral)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.themeCoral.opacity(0.12))
        )
        .accessibilityElement(children: .combine)
    }

    private var emptyStateView: some View {
        VStack(spacing: 5) {
            Image(systemName: "calendar")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.themeGreen.opacity(0.45))

            Text(t(L10n.string("今天沒有安排"), "Nothing planned"))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(.themeText.opacity(0.55))

            Text(t(L10n.string("點一下有圓點的日子"), "Tap a day with a dot."))
                .font(.system(size: 11.5, design: .rounded))
                .foregroundColor(.themeText.opacity(0.38))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.themeCard)
        )
    }

    // MARK: - Timeline canvas

    private func timelineCanvas(width: CGFloat, layout: DayLayout) -> some View {
        let trackWidth = max(width - Metrics.labelWidth - Metrics.trackGap, 60)

        return ZStack(alignment: .topLeading) {
            hourRows(width: width)

            ForEach(layout.slots) { slot in
                blockView(slot: slot, trackWidth: trackWidth)
                    .offset(
                        x: Metrics.labelWidth + Metrics.trackGap
                            + CGFloat(slot.lane) * (trackWidth / CGFloat(max(slot.laneCount, 1))),
                        y: CGFloat(slot.startMinute) / 60 * Metrics.hourHeight
                    )
            }
        }
        .frame(width: width, height: Metrics.totalHeight, alignment: .topLeading)
        // 最短方塊 26pt、23:45 開始的任務會超出畫布，裁掉才不會壓到下方內容。
        .clipped()
    }

    private func hourRows(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                HStack(alignment: .top, spacing: Metrics.trackGap) {
                    Text(CalendarHubView.hourLabel(hour))
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundColor(.themeText.opacity(0.35))
                        .frame(width: Metrics.labelWidth, alignment: .trailing)
                        .offset(y: -4)

                    Rectangle()
                        .fill(Color.themeBorder.opacity(hour % 6 == 0 ? 0.75 : 0.4))
                        .frame(height: 1)
                }
                .frame(height: Metrics.hourHeight, alignment: .top)
            }
        }
        .frame(width: width, height: Metrics.totalHeight, alignment: .topLeading)
    }

    private func blockView(slot: Slot, trackWidth: CGFloat) -> some View {
        let laneWidth = trackWidth / CGFloat(max(slot.laneCount, 1))
        // 不再用 34pt 當下限：3 欄以上時下限會比車道還寬，方塊會互相蓋住。
        let width = max(laneWidth - 5, 12)
        let height = max(CGFloat(slot.endMinute - slot.startMinute) / 60 * Metrics.hourHeight - 3, 26)
        let showsSubtitle = height >= 42
        let tint = CalendarHubView.tint(for: slot.goal.subject)
        let completed = slot.goal.isCompleted

        return NavigationLink(value: slot.goal) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    Text(slot.goal.title.isEmpty ? t(L10n.string("任務"), "Task") : slot.goal.title)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .strikethrough(completed)
                        .foregroundColor(completed ? Color.themeText.opacity(0.45) : Color.themeText)
                        .lineLimit(1)

                    if completed {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.themeGreen)
                    }
                }

                if showsSubtitle {
                    Text(subtitle(for: slot.goal))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(completed ? 0.32 : 0.5))
                        .lineLimit(1)
                }
            }
            .padding(.leading, 7)
            .padding(.trailing, slot.isConflicting ? 13 : 5)
            .padding(.vertical, showsSubtitle ? 3 : 0)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(completed ? Color.themeBorder.opacity(0.3) : tint.opacity(0.16))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(slot.isConflicting ? Color.themeCoral : Color.clear, lineWidth: 1)
            )
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(completed ? tint.opacity(0.35) : tint)
                    .frame(width: 3)
                    .padding(.vertical, 4)
            }
            .overlay(alignment: .topTrailing) {
                if slot.isConflicting {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.themeCoral)
                        .padding(2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(accessibilityText(for: slot)))
    }

    // MARK: - Data

    private func reload() {
        goals = GoalStorage.load()
    }

    private func select(_ day: Date) {
        let calendar = CalendarHubView.mondayFirst
        let target = calendar.startOfDay(for: day)

        withAnimation(.easeInOut(duration: 0.16)) {
            selectedDay = target
            if !calendar.isDate(target, equalTo: visibleMonth, toGranularity: .month) {
                visibleMonth = CalendarHubView.monthStart(target)
            }
        }
    }

    private func shiftMonth(by delta: Int) {
        let calendar = CalendarHubView.mondayFirst
        guard let nextMonth = calendar.date(
            byAdding: .month,
            value: delta,
            to: CalendarHubView.monthStart(visibleMonth)
        ) else { return }

        let dayNumber = calendar.component(.day, from: selectedDay)
        let daysInMonth = calendar.range(of: .day, in: .month, for: nextMonth)?.count ?? 28

        withAnimation(.easeInOut(duration: 0.16)) {
            visibleMonth = nextMonth
            if let moved = calendar.date(
                byAdding: .day,
                value: min(dayNumber, daysInMonth) - 1,
                to: nextMonth
            ) {
                selectedDay = calendar.startOfDay(for: moved)
            }
        }
    }

    private var monthDays: [Date] {
        let calendar = CalendarHubView.mondayFirst
        let firstOfMonth = CalendarHubView.monthStart(visibleMonth)
        guard let range = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return []
        }

        let leading = (calendar.component(.weekday, from: firstOfMonth) - calendar.firstWeekday + 7) % 7
        let cellCount = Int(ceil(Double(leading + range.count) / 7.0)) * 7
        guard let firstVisible = calendar.date(byAdding: .day, value: -leading, to: firstOfMonth) else {
            return []
        }

        return (0..<cellCount).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: firstVisible)
        }
    }

    private var goalCountsByDay: [Date: Int] {
        var counts: [Date: Int] = [:]
        for goal in goals {
            counts[CalendarHubView.dayStart(goal.startTime), default: 0] += 1
        }
        return counts
    }

    private func goalsForDay(_ day: Date) -> [Goal] {
        let calendar = CalendarHubView.mondayFirst
        return goals
            .filter { calendar.isDate($0.startTime, inSameDayAs: day) }
            .sorted { lhs, rhs in
                if lhs.startTime != rhs.startTime { return lhs.startTime < rhs.startTime }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    private func dayLayout(for items: [Goal]) -> DayLayout {
        guard !items.isEmpty else {
            return DayLayout(slots: [], conflictCount: 0)
        }

        var ranges: [(goal: Goal, start: Int, end: Int)] = []
        ranges.reserveCapacity(items.count)

        for goal in items {
            let start = min(max(CalendarHubView.minutesFromMidnight(goal.startTime), 0), 1439)
            // 用使用者真正設定的結束時間算長度；endTime 不合理（早於/等於開始）才退回 estimatedMinutes。
            // 跨午夜的任務畫到 24:00 為止，避免被縮成幾分鐘。
            let endMinute = CalendarHubView.minutesFromMidnight(goal.endTime)
            let sameDay = CalendarHubView.mondayFirst.isDate(goal.endTime,
                                                             inSameDayAs: goal.startTime)
            let end = sameDay ? min(max(endMinute, start + 5), 1440) : 1440
            ranges.append((goal, start, end))
        }

        // Overlapping pairs for the selected day.
        var conflictingIDs = Set<UUID>()

        if ranges.count > 1 {
            for i in 0..<(ranges.count - 1) {
                for j in (i + 1)..<ranges.count {
                    if ranges[i].start < ranges[j].end && ranges[j].start < ranges[i].end {
                        conflictingIDs.insert(ranges[i].goal.id)
                        conflictingIDs.insert(ranges[j].goal.id)
                    }
                }
            }
        }

        // Greedy lane packing inside overlapping clusters.
        var laneIndices = Array(repeating: 0, count: ranges.count)
        var clusterIndices = Array(repeating: 0, count: ranges.count)
        var laneEnds: [Int] = []
        var cluster = 0
        var clusterEnd = 0

        for i in ranges.indices {
            if i == 0 || ranges[i].start >= clusterEnd {
                cluster = (i == 0) ? 0 : cluster + 1
                clusterEnd = ranges[i].end
                laneEnds.removeAll(keepingCapacity: true)
            } else {
                clusterEnd = max(clusterEnd, ranges[i].end)
            }
            clusterIndices[i] = cluster

            var lane = 0
            while lane < laneEnds.count && laneEnds[lane] > ranges[i].start {
                lane += 1
            }
            if lane == laneEnds.count {
                laneEnds.append(ranges[i].end)
            } else {
                laneEnds[lane] = ranges[i].end
            }
            laneIndices[i] = lane
        }

        var laneCountByCluster: [Int: Int] = [:]
        for i in ranges.indices {
            let count = laneIndices[i] + 1
            laneCountByCluster[clusterIndices[i]] = max(laneCountByCluster[clusterIndices[i]] ?? 1, count)
        }

        let slots = ranges.indices.map { index -> Slot in
            Slot(
                goal: ranges[index].goal,
                startMinute: ranges[index].start,
                endMinute: ranges[index].end,
                lane: laneIndices[index],
                laneCount: laneCountByCluster[clusterIndices[index]] ?? 1,
                isConflicting: conflictingIDs.contains(ranges[index].goal.id)
            )
        }

        return DayLayout(slots: slots, conflictCount: conflictingIDs.count)
    }

    // MARK: - Copy

    private func subtitle(for goal: Goal) -> String {
        let range = timeRangeText(for: goal)
        let subject = goal.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return subject.isEmpty ? range : "\(subject) · \(range)"
    }

    private func timeRangeText(for goal: Goal) -> String {
        // 顯示真正設定的結束時間（不是 estimatedMinutes 推算）。
        let start = CalendarHubView.timeFormatter.string(from: goal.startTime)
        let finish = CalendarHubView.timeFormatter.string(from: goal.endTime)
        return "\(start) – \(finish)"
    }

    private func accessibilityText(for slot: Slot) -> String {
        var parts: [String] = [slot.goal.title.isEmpty ? t(L10n.string("任務"), "Task") : slot.goal.title]

        let subject = slot.goal.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !subject.isEmpty {
            parts.append(subject)
        }

        parts.append(timeRangeText(for: slot.goal))
        parts.append(t(L10n.format("%@ 優先", "\(slot.goal.priority.title)"), "\(slot.goal.priority.title) priority"))

        if slot.goal.isCompleted {
            parts.append(t(L10n.string("已完成"), "Completed"))
        }
        if slot.isConflicting {
            parts.append(t(L10n.string("與其他任務時間衝突"), "Clashes with another task"))
        }

        return parts.joined(separator: t("，", ", "))
    }

    private func dayAccessibilityLabel(_ day: Date, goalCount: Int) -> String {
        var parts: [String] = []

        if CalendarHubView.mondayFirst.isDateInToday(day) {
            parts.append(t(L10n.string("今天"), "Today"))
        }

        parts.append(CalendarHubView.accessibilityDayLabel(for: day))

        if goalCount == 0 {
            parts.append(t(L10n.string("沒有任務"), "No tasks"))
        } else if goalCount == 1 {
            parts.append(t(L10n.string("1 個任務"), "1 task"))
        } else {
            parts.append(t(L10n.format("%@ 個任務", "\(goalCount)"), "\(goalCount) tasks"))
        }

        return parts.joined(separator: t("，", ", "))
    }

    /// 這個畫面原本是英文優先；中文模式下走中文，英文模式保留英文。
    private func t(_ zh: String, _ en: String) -> String {
        L10n.isChinese ? zh : en
    }

    // MARK: - Helpers

    private static var mondayFirst: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }

    private static func monthStart(_ date: Date) -> Date {
        let calendar = CalendarHubView.mondayFirst
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? calendar.startOfDay(for: date)
    }

    private static func dayStart(_ date: Date) -> Date {
        CalendarHubView.mondayFirst.startOfDay(for: date)
    }

    private static func minutesFromMidnight(_ date: Date) -> Int {
        let components = CalendarHubView.mondayFirst.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func hourLabel(_ hour: Int) -> String {
        (hour < 10 ? "0" : "") + String(hour) + ":00"
    }

    /// Stable (non-randomised) subject colour.
    private static func tint(for subject: String) -> Color {
        let palette: [Color] = [.themeGreen, .themeYellow, .themeCoral, .themeSage, .orange]
        let key = subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if key.isEmpty {
            return palette[0]
        }

        var hash: UInt64 = 5381
        for byte in key.utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }

        return palette[Int(hash % UInt64(palette.count))]
    }

    private static var weekdaySymbols: [String] {
        L10n.isChinese ? [L10n.string("一"), L10n.string("二"), L10n.string("三"), L10n.string("四"), L10n.string("五"), L10n.string("六"), L10n.string("日")]
                       : ["M", "T", "W", "T", "F", "S", "S"]
    }

    /// VoiceOver 的日期要跟介面語言一致（中文不該唸英文）。
    private static func accessibilityDayLabel(for day: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: L10n.isChinese ? "zh_Hant" : "en_US")
        formatter.setLocalizedDateFormatFromTemplate("MMMMdEEEE")
        return formatter.string(from: day)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
