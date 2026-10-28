//
//  MapView.swift
//  LetGoRunPet
//
//  地点页（负责人：Hang）
//  地图先用占位矩形，之后接 MapKit。
//

import SwiftUI

struct MapView: View {
    @State private var searchText = ""

    var body: some View {
        ZStack {
            // 浅草绿背景
            Color.themeBg
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {

                    // 顶部标题
                    Text("地点")
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)

                    // 搜索框
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color.themeBorder)

                        TextField("搜索地点", text: $searchText)
                            .font(.system(.body, design: .rounded))
                            .foregroundColor(Color.themeText)
                    }
                    .padding(14)
                    .background(Color.themeCard)
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.themeBorder, lineWidth: 2)
                    )

                    // 地图占位：一个 Rectangle 假装是地图
                    ZStack {
                        Rectangle()
                            .fill(Color.themeGreen.opacity(0.25))

                        VStack(spacing: 8) {
                            Text("🗺️")
                                .font(.system(size: 48))
                            Text("地图占位")
                                .font(.system(.footnote, design: .rounded))
                                .foregroundColor(Color.themeText.opacity(0.6))
                        }
                    }
                    .frame(height: 220)
                    .cornerRadius(24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.themeBorder, lineWidth: 2)
                    )

                    // 地点列表
                    ForEach(mockPlaces) { place in
                        placeRow(place)
                    }
                }
                .padding(20)
            }
        }
    }

    // MARK: - 单个地点

    private func placeRow(_ place: PlaceItem) -> some View {
        HStack(spacing: 12) {
            // 分类图标
            Text(place.category == "study_spot" ? "📚" : "🍜")
                .font(.system(size: 24))
                .frame(width: 52, height: 52)
                .background(Color.themeYellow.opacity(0.6))
                .cornerRadius(16)

            VStack(alignment: .leading, spacing: 4) {
                Text(place.name)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText)

                Text(place.address)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
            }

            Spacer()

            // 距离
            Text(place.distance)
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeGreen)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.themeGreen.opacity(0.15))
                .cornerRadius(12)
        }
        .padding(14)
        .background(Color.themeCard)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }
}

struct MapView_Previews: PreviewProvider {
    static var previews: some View {
        MapView()
    }
}
