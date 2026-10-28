//
//  StatsView.swift
//  LetGoRunPet
//
//  统计页（负责人：Leaves）
//  第一周只放假柱状图占位，真实图表后面再做。
//

import SwiftUI

struct StatsView: View {

    private let weekLabels = ["一", "二", "三", "四", "五", "六", "日"]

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

                    // 占位卡片 1：本周专注时长（假柱状图）
                    barChartCard(
                        title: "本周专注时长（分钟）",
                        values: [60, 90, 45, 120, 80, 30, 70]
                    )

                    // 占位卡片 2：每日完成任务数（假柱状图）
                    barChartCard(
                        title: "每日完成任务（个）",
                        values: [3, 5, 2, 6, 4, 1, 4]
                    )
                }
                .padding(20)
            }
        }
    }

    // MARK: - 假柱状图卡片

    private func barChartCard(title: String, values: [Int]) -> some View {
        let maxValue = values.max() ?? 1
        let highlightIndex = values.firstIndex(of: maxValue) ?? 0

        return VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            // 柱子（假数据，高度按比例画）
            HStack(alignment: .bottom, spacing: 14) {
                ForEach(values.indices, id: \.self) { index in
                    VStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(index == highlightIndex ? Color.themeYellow : Color.themeGreen)
                            .frame(
                                width: 24,
                                height: CGFloat(values[index]) / CGFloat(maxValue) * 110
                            )

                        Text(weekLabels[index])
                            .font(.system(.caption2, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.6))
                    }
                }

                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
