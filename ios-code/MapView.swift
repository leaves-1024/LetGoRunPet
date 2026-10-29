//
//  MapView.swift
//  LetGoRunPet
//
//  地点页（负责人：Hang）
//  MapKit 真实地图 + 当前定位 + 搜索过滤 + 分类 Chips + 收藏（iOS 16 语法）。
//

import SwiftUI
import MapKit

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

/// 地图标注数据（地点读 MockData，经纬度用本地临时坐标）
private struct PlaceAnnotation: Identifiable {
    let id: String
    let name: String
    let coordinate: CLLocationCoordinate2D
}

struct MapView: View {
    @StateObject private var locationManager = LocationManager()

    @State private var searchText = ""
    @State private var selectedChip = "全部"
    @State private var favorites: Set<String> = []
    @State private var weather: WeatherState = .loading
    @State private var selectedPlaceID: String?

    /// 地图显示区域：默认香港中心，定位到手后居中到当前位置
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 22.3193, longitude: 114.1694),
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )

    /// 分类 Chips
    private let chips = ["全部", "咖啡馆", "图书馆", "自习室", "户外"]

    var body: some View {
        ZStack {
            // 浅草绿背景
            Color.themeBg
                .ignoresSafeArea()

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

                // 分类 Chips（水平滚动）
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(chips, id: \.self) { chip in
                            Button(action: {
                                selectedChip = chip
                            }) {
                                Text(chip)
                                    .font(.system(.footnote, design: .rounded).weight(.bold))
                                    .foregroundColor(selectedChip == chip ? Color.themeCard : Color.themeText)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(selectedChip == chip ? Color.themeGreen : Color.themeCard)
                                    .cornerRadius(16)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16)
                                            .stroke(Color.themeBorder, lineWidth: selectedChip == chip ? 0 : 1.5)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                }

                // 真实地图（iOS 16 语法：Map(coordinateRegion:...)）
                Map(coordinateRegion: $region,
                    showsUserLocation: true,
                    annotationItems: filteredAnnotations) { place in
                    MapAnnotation(coordinate: place.coordinate) {
                        VStack(spacing: 2) {
                            // 图钉：收藏时换星标 + 暖黄高亮
                            Image(systemName: favorites.contains(place.id) ? "star.circle.fill" : "mappin.circle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(favorites.contains(place.id) ? Color.themeYellow : Color.themeGreen)
                                .background(Circle().fill(Color.white))

                            // 点击图钉弹出名称
                            if selectedPlaceID == place.id {
                                Text(place.name)
                                    .font(.system(.caption2, design: .rounded).weight(.bold))
                                    .foregroundColor(Color.themeText)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.themeCard)
                                    .cornerRadius(8)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Color.themeBorder, lineWidth: 1.5)
                                    )
                                    .transition(.scale)
                            }
                        }
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3)) {
                                selectedPlaceID = (selectedPlaceID == place.id) ? nil : place.id
                            }
                        }
                    }
                }
                .frame(height: 240)
                .cornerRadius(24)
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color.themeBorder, lineWidth: 2)
                )

                // 地点卡片列表（和图钉同受 Chips + 搜索过滤）
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        if filteredPlaces.isEmpty {
                            Text("收藏你喜欢的专注地，方便下次快速找到")
                                .font(.system(.footnote, design: .rounded))
                                .foregroundColor(Color.themeText.opacity(0.6))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(filteredPlaces) { place in
                                placeCard(place)
                            }
                        }
                    }
                    .padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(20)
        }
        // 天气只请求一次，不放 body 里反复触发
        .task {
            await loadWeather()
        }
        // 请求定位权限并开始定位
        .onAppear {
            locationManager.requestPermission()
            locationManager.startUpdating()
        }
        // 定位到手后地图居中到当前位置（拿不到就保持香港默认）
        .onReceive(locationManager.$coordinate) { coord in
            guard let coord else { return }
            withAnimation {
                region.center = coord
            }
        }
    }

    // MARK: - 地点分类与坐标（MockData 没有的两份本地补充数据）

    /// 分类标签（Chips 用）。老王面馆按「吃喝」归入咖啡馆类，如需调整改这里一行
    private let placeCategories: [String: String] = [
        "place-1": "图书馆",
        "place-2": "自习室",
        "place-3": "咖啡馆",
        "place-4": "咖啡馆"
    ]

    /// MockData 没有经纬度，这里先配 4 个临时香港坐标，等真实坐标替换本表即可
    private let placeCoordinates: [String: CLLocationCoordinate2D] = [
        "place-1": CLLocationCoordinate2D(latitude: 22.3360, longitude: 114.1740),
        "place-2": CLLocationCoordinate2D(latitude: 22.3210, longitude: 114.1690),
        "place-3": CLLocationCoordinate2D(latitude: 22.3100, longitude: 114.1650),
        "place-4": CLLocationCoordinate2D(latitude: 22.3050, longitude: 114.1750)
    ]

    // MARK: - 过滤（Chips + 搜索）

    /// Chips + 搜索词双重过滤后的地点
    private var filteredPlaces: [PlaceItem] {
        mockPlaces.filter { place in
            let matchChip = (selectedChip == "全部") || (placeCategories[place.id] == selectedChip)
            let matchSearch = searchText.isEmpty
                || place.name.localizedCaseInsensitiveContains(searchText)
            return matchChip && matchSearch
        }
    }

    /// 图钉数据（与列表同一套过滤）
    private var filteredAnnotations: [PlaceAnnotation] {
        filteredPlaces.compactMap { place in
            guard let coordinate = placeCoordinates[place.id] else { return nil }
            return PlaceAnnotation(id: place.id,
                                   name: place.name,
                                   coordinate: coordinate)
        }
    }

    // MARK: - 单个地点卡片

    private func placeCard(_ place: PlaceItem) -> some View {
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

                // 分类标签
                Text(placeCategories[place.id] ?? "其他")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeGreen)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.themeGreen.opacity(0.15))
                    .cornerRadius(10)
            }

            Spacer()

            // 星标收藏：点击切换空心/实心
            Button(action: {
                if favorites.contains(place.id) {
                    favorites.remove(place.id)
                } else {
                    favorites.insert(place.id)
                }
            }) {
                Image(systemName: favorites.contains(place.id) ? "star.fill" : "star")
                    .font(.system(size: 20))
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
}

struct MapView_Previews: PreviewProvider {
    static var previews: some View {
        MapView()
    }
}
