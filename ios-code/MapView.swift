//
//  MapView.swift
//  LetGoRunPet
//
//  地点页（负责人：Hang）
//  地图先用占位矩形，之后接 MapKit。
//

import SwiftUI

// MARK: - 天气接口模型（Open-Meteo current_weather）

private struct WeatherResponse: Decodable {
    let currentWeather: CurrentWeather

    enum CodingKeys: String, CodingKey {
        case currentWeather = "current_weather"
    }
}

private struct CurrentWeather: Decodable {
    let temperature: Double
}

/// 天气展示状态：加载中 / 成功 / 失败
private enum WeatherState {
    case loading
    case success(temperature: Double)
    case failure
}

struct MapView: View {
    @State private var searchText = ""
    @State private var favorites: Set<String> = []
    @State private var weather: WeatherState = .loading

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

                    // 天气行（Networked：Open-Meteo，香港）
                    weatherRow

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

                    // 地点列表（按搜索词过滤）
                    ForEach(filteredPlaces) { place in
                        placeRow(place)
                    }

                    // 搜索无结果提示
                    if filteredPlaces.isEmpty {
                        Text("没有匹配「\(searchText)」的地点")
                            .font(.system(.footnote, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.6))
                            .padding(.top, 8)
                    }
                }
                .padding(20)
            }
        }
        // 只请求一次，不放 body 里反复触发
        .task {
            await loadWeather()
        }
    }

    // MARK: - 天气行（Networked）

    private var weatherRow: some View {
        HStack(spacing: 8) {
            switch weather {
            case .loading:
                ProgressView()
                Text("天气加载中…")
            case .success(let temperature):
                Text("🌡️")
                Text("香港今天 \(String(format: "%.0f", temperature))°C")
            case .failure:
                Image(systemName: "wifi.exclamationmark")
                Text("天气加载失败")
            }

            Spacer()
        }
        .font(.system(.footnote, design: .rounded))
        .foregroundColor(Color.themeText.opacity(0.7))
        .padding(12)
        .background(Color.themeCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    // MARK: - 搜索过滤

    /// 搜索词非空时，只显示名称包含关键词的地点
    private var filteredPlaces: [PlaceItem] {
        guard !searchText.isEmpty else { return mockPlaces }
        return mockPlaces.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    // MARK: - 联网（Open-Meteo）

    /// URLSession 请求免费公开 API，失败降级为「天气加载失败」
    private func loadWeather() async {
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=22.3193&longitude=114.1694&current_weather=true") else {
            weather = .failure
            return
        }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let response = try JSONDecoder().decode(WeatherResponse.self, from: data)
            weather = .success(temperature: response.currentWeather.temperature)
        } catch {
            weather = .failure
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

            // 收藏星标：点击切换空心/实心
            Button(action: {
                if favorites.contains(place.id) {
                    favorites.remove(place.id)
                } else {
                    favorites.insert(place.id)
                }
            }) {
                Image(systemName: favorites.contains(place.id) ? "star.fill" : "star")
                    .font(.system(size: 18))
                    .foregroundColor(favorites.contains(place.id) ? Color.themeYellow : Color.themeBorder)
            }
            .buttonStyle(.plain)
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
