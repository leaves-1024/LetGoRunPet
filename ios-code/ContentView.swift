//
//  ContentView.swift
//  LetGoRunPet
//
//  5 个 Tab：今日 / 专注 / 地点 / 伙伴 / 统计
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            // 1. 今日
            TodayView()
                .tabItem {
                    Image(systemName: "sun.max.fill")
                    Text("今日")
                }

            // 2. 专注
            FocusView()
                .tabItem {
                    Image(systemName: "timer")
                    Text("专注")
                }

            // 3. 地点
            MapView()
                .tabItem {
                    Image(systemName: "map.fill")
                    Text("地点")
                }

            // 4. 伙伴（宠物页）
            PetView()
                .tabItem {
                    Image(systemName: "pawprint.fill")
                    Text("伙伴")
                }

            // 5. 统计
            StatsView()
                .tabItem {
                    Image(systemName: "chart.bar.fill")
                    Text("统计")
                }
        }
        .tint(Color.themeGreen)   // 选中颜色用主色
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
