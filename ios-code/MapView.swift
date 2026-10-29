//
//  MapView.swift
//  LetGoRunPet
//
//  地点页（负责人：Hang）
//  地图已接 MapKit + 当前定位（iOS 16 语法）。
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
    let category: String
    let coordinate: CLLocationCoordinate2D
}

struct MapView: View {
    @StateObject private var locationManager = LocationManager()

    @State private var searchText = ""
    @State private var weather: WeatherState = .loading
    @State private var selectedPlaceID: String?

    /// 地图显示区域：默认香港中心，定位到手后居中到当前位置
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 22.3193, longitude: 114.1694),
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )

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

                // 搜索框（UI 保留，过滤逻辑后续接入）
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

                // 真实地图（iOS 16 语法：Map(coordinateRegion:...)）
                Map(coordinateRegion: $region,
                    showsUserLocation: true,
                    annotationItems: placeAnnotations) { place in
                    MapAnnotation(coordinate: place.coordinate) {
                        VStack(spacing: 2) {
                            // 图钉（MapMarker 样式）
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(place.category == "study_spot" ? Color.themeGreen : Color.themeYellow)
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .cornerRadius(24)
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color.themeBorder, lineWidth: 2)
                )
                .padding(.bottom, 4)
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

    // MARK: - 地图标注（MockData 地点 + 本地临时坐标）

    /// MockData 没有经纬度，这里先配 4 个临时香港坐标，等 Leaves 给真实坐标替换本表即可
    private let placeCoordinates: [String: CLLocationCoordinate2D] = [
        "place-1": CLLocationCoordinate2D(latitude: 22.3360, longitude: 114.1740),
        "place-2": CLLocationCoordinate2D(latitude: 22.3210, longitude: 114.1690),
        "place-3": CLLocationCoordinate2D(latitude: 22.3100, longitude: 114.1650),
        "place-4": CLLocationCoordinate2D(latitude: 22.3050, longitude: 114.1750)
    ]

    private var placeAnnotations: [PlaceAnnotation] {
        mockPlaces.compactMap { place in
            guard let coordinate = placeCoordinates[place.id] else { return nil }
            return PlaceAnnotation(id: place.id,
                                   name: place.name,
                                   category: place.category,
                                   coordinate: coordinate)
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
