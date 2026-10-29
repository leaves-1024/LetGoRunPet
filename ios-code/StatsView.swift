//
//  StatsView.swift
//  LetGoRunPet
//
//  统计页（负责人：Leaves）
//  Swift Charts 真图表（iOS 16），数据先写死。
//

import SwiftUI
import Charts

/// 一周数据点
private struct DayValue: Identifiable {
    let id = UUID()
    let day: String
    let value: Double
}

struct StatsView: View {
    /// 入场生长动画开关（onAppear 后从 0 长到真实值）
    @State private var animateIn = false

    /// 本周专注时长（分钟，写死演示数据）
    private let focusMinutes: [DayValue] = [
        DayValue(day: "周一", value: 60),
        DayValue(day: "周二", value: 90),
        DayValue(day: "周三", value: 45),
        DayValue(day: "周四", value: 120),
        DayValue(day: "周五", value: 80),
        DayValue(day: "周六", value: 30),
        DayValue(day: "周日", value: 70)
    ]

    /// 每日完成任务（个，写死演示数据）
    private let taskCounts: [DayValue] = [
        DayValue(day: "周一", value: 3),
        DayValue(day: "周二", value: 5),
        DayValue(day: "周三", value: 2),
        DayValue(day: "周四", value: 6),
        DayValue(day: "周五", value: 4),
        DayValue(day: "周六", value: 1),
        DayValue(day: "周日", value: 4)
    ]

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
                    chartCard(title: "本周专注时长（分钟）", data: focusMinutes)

                    // 图表卡片 2：每日完成任务数
                    chartCard(title: "每日完成任务（个）", data: taskCounts)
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

    private func chartCard(title: String, data: [DayValue]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            // 周一到周日 7 个柱子（动森绿）
            Chart(data) { item in
                BarMark(
                    x: .value("星期", item.day),
                    y: .value("数值", animateIn ? item.value : 0)
                )
                .foregroundStyle(Color.themeGreen)
            }
            .frame(height: 180)
        }
        .padding(18)
        .background(Color.themeCard)
        .cornerRadius(24)
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }
}

struct StatsView_Previews: PreviewProvider {
    static var previews: some View {
        StatsView()
    }
}
