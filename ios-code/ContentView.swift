import SwiftUI
import UIKit

struct ContentView: View {
    /// 用 Int 做 tag，顺序即 Tab 顺序：Today / Focus / Map / Pet / Stats
    @State private var selection: Int = 0

    init() {
        // 让 TabBar 底色跟设计稿一致（默认是半透明材质，会把 stage 底色透出来）
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Color.card)
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some View {
        TabView(selection: $selection) {
            TodayView()
                .tabItem { Label("Today", systemImage: "calendar") }
                .tag(0)

            FocusView()
                .tabItem { Label("Focus", systemImage: "timer") }
                .tag(1)

            MapView()
                .tabItem { Label("Map", systemImage: "map") }
                .tag(2)

            PetView()
                .tabItem { Label("Pet", systemImage: "pawprint") }
                .tag(3)

            StatsView()
                .tabItem { Label("Stats", systemImage: "chart.bar") }
                .tag(4)
        }
        .tint(Color.accent)
        .background(Color.stage)
    }
}

#Preview {
    ContentView()
}
