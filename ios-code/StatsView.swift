import SwiftUI

struct StatsView: View {
    var body: some View {
        ZStack {
            Color.stage.ignoresSafeArea()

            VStack(spacing: 10) {
                Image(systemName: "chart.bar")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.accent)

                Text("统计")
                    .font(.title3.bold())
                    .foregroundStyle(Color.text)

                Text("两个柱状图（M9 待实现）")
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
            }
        }
    }
}

#Preview {
    StatsView()
}
