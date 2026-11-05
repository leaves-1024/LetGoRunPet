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

    /// 入场生长动画开关（onAppear 后从 0 长到真实值）
    @State private var animateIn = false

    private let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    /// 最近 7 天（含今天），从旧到新
    private var weekDays: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<7).reversed().compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }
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
        ZStack {
            // 浅草绿背景
            Color.themeBg
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {

                    // 顶部标题
                    Text("统计")
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)

                    // 图表卡片 1：本周专注时长
                    chartCard(
                        title: "最近 7 天专注时长（分钟）",
                        emptyHint: "还没有专注记录，完成一次专注后会出现在这里",
                        data: focusData
                    )

                    // 图表卡片 2：每日完成任务数
                    chartCard(
                        title: "最近 7 天完成任务（个）",
                        emptyHint: "还没有完成记录，勾选一个任务试试",
                        data: taskData
                    )
                }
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

    // MARK: - 图表卡片（Swift Charts）

    private func chartCard(title: String, emptyHint: String, data: [DayValue]) -> some View {
        let maxValue = data.map { $0.value }.max() ?? 0
        let isEmpty = maxValue == 0
        let today = Calendar.current.startOfDay(for: Date())

        return VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Chart(data) { item in
                BarMark(
                    x: .value("星期", item.label),
                    y: .value("数值", animateIn ? item.value : 0)
                )
                // 今天用暖黄突出，其余用草绿
                .foregroundStyle(Calendar.current.isDate(item.date, inSameDayAs: today)
                                 ? Color.themeYellow
                                 : Color.themeGreen)
            }
            // 全 0 时给一条 1 的纵轴，柱子不会挤成一条线
            .chartYScale(domain: 0...max(1, maxValue * 1.15))
            .frame(height: 180)

            if isEmpty {
                Text(emptyHint)
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.55))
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
