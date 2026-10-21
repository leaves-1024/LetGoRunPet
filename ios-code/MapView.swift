import SwiftUI

struct MapView: View {
    var body: some View {
        ZStack {
            Color.stage.ignoresSafeArea()

            VStack(spacing: 10) {
                Image(systemName: "map")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.accent)

                Text("地图")
                    .font(.title3.bold())
                    .foregroundStyle(Color.text)

                Text("搜索 / 标注 / 收藏（M10 待实现）")
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
            }
        }
    }
}

#Preview {
    MapView()
}
