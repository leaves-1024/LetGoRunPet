//
//  MapView.swift
//  LetGoRunPet
//
//  Map & Places（负责人：Pun Chung Hang）
//
//  设计目标：
//  1. 竖屏 / 横屏都不让列表盖住地图：横屏改成「地图 + 右侧列表」，竖屏改成上下分栏，
//     列表不再浮在地图上。
//  2. 选中地点后进入详情，可直接规划路线（App 内预览 + 转交 Apple 地图）。
//  3. 搜索用 3×3 分块突破 MKLocalSearch 单次约 25 个的限制，
//     列表一次可以显示远多于 25 个，并且可以「加载更多」继续切分。
//
//  兼容性：只用 iOS 16 已有的 Map(coordinateRegion:) / MapAnnotation 写法，
//  不使用 iOS 17 的 Map(position:)、Marker、MapCameraPosition。
//

import SwiftUI
import MapKit
import CoreLocation
import UIKit

// MARK: - 香港 18 区

struct HKDistrict: Identifiable, Hashable {
    let name: String
    let center: CLLocationCoordinate2D

    var id: String { name }

    static func == (lhs: HKDistrict, rhs: HKDistrict) -> Bool {
        lhs.name == rhs.name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}

let hkDistricts: [HKDistrict] = [
    HKDistrict(name: "中西区", center: CLLocationCoordinate2D(latitude: 22.286, longitude: 114.150)),
    HKDistrict(name: "湾仔区", center: CLLocationCoordinate2D(latitude: 22.276, longitude: 114.173)),
    HKDistrict(name: "东区", center: CLLocationCoordinate2D(latitude: 22.284, longitude: 114.224)),
    HKDistrict(name: "南区", center: CLLocationCoordinate2D(latitude: 22.248, longitude: 114.155)),
    HKDistrict(name: "油尖旺区", center: CLLocationCoordinate2D(latitude: 22.312, longitude: 114.170)),
    HKDistrict(name: "深水埗区", center: CLLocationCoordinate2D(latitude: 22.331, longitude: 114.162)),
    HKDistrict(name: "九龙城区", center: CLLocationCoordinate2D(latitude: 22.328, longitude: 114.191)),
    HKDistrict(name: "黄大仙区", center: CLLocationCoordinate2D(latitude: 22.342, longitude: 114.199)),
    HKDistrict(name: "观塘区", center: CLLocationCoordinate2D(latitude: 22.314, longitude: 114.222)),
    HKDistrict(name: "荃湾区", center: CLLocationCoordinate2D(latitude: 22.371, longitude: 114.113)),
    HKDistrict(name: "屯门区", center: CLLocationCoordinate2D(latitude: 22.392, longitude: 113.972)),
    HKDistrict(name: "元朗区", center: CLLocationCoordinate2D(latitude: 22.444, longitude: 114.027)),
    HKDistrict(name: "北区", center: CLLocationCoordinate2D(latitude: 22.502, longitude: 114.128)),
    HKDistrict(name: "大埔区", center: CLLocationCoordinate2D(latitude: 22.450, longitude: 114.167)),
    HKDistrict(name: "沙田区", center: CLLocationCoordinate2D(latitude: 22.385, longitude: 114.195)),
    HKDistrict(name: "西贡区", center: CLLocationCoordinate2D(latitude: 22.382, longitude: 114.271)),
    HKDistrict(name: "葵青区", center: CLLocationCoordinate2D(latitude: 22.363, longitude: 114.139)),
    HKDistrict(name: "离岛区", center: CLLocationCoordinate2D(latitude: 22.261, longitude: 113.950))
]

// MARK: - 列表 / 收藏

enum MapPanelMode: String, CaseIterable, Identifiable {
    case nearby
    case favourites

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nearby: return "附近"
        case .favourites: return "收藏"
        }
    }

    var symbolName: String {
        switch self {
        case .nearby: return "location.magnifyingglass"
        case .favourites: return "star.fill"
        }
    }
}

// MARK: - 主页面

struct MapView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @StateObject private var locationService = LocationService()
    @StateObject private var favourites = MapFavouritesStore()
    @StateObject private var viewModel = MapViewModel()

    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 22.3193, longitude: 114.1694),
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )

    @State private var selectedDistrict: HKDistrict?
    @State private var selectedPlace: MapPlace?
    @State private var panelMode: MapPanelMode = .nearby
    @State private var routePlace: MapPlace?
    @State private var mapFraction: CGFloat = 0.44
    @State private var dragStartFraction: CGFloat?
    @State private var hasCenteredOnUser = false
    @State private var pendingCenterOnUser = false
    @State private var showLocationAlert = false
    @FocusState private var searchFieldFocused: Bool

    var body: some View {
        GeometryReader { geo in
            let sideBySide = geo.size.width > geo.size.height || horizontalSizeClass == .regular

            Group {
                if sideBySide {
                    HStack(spacing: 0) {
                        mapArea
                        Rectangle()
                            .fill(Color.themeBorder.opacity(0.25))
                            .frame(width: 1)
                        panel(isSideBySide: true)
                            .frame(width: panelWidth(for: geo.size))
                    }
                } else {
                    VStack(spacing: 0) {
                        mapArea
                            .frame(height: mapHeight(for: geo.size))
                        panelHandle(availableHeight: geo.size.height)
                        panel(isSideBySide: false)
                    }
                }
            }
            .background(Color.themeBg)
        }
        .background(Color.themeBg)
        .sheet(item: $routePlace) { place in
            PlaceRouteView(destination: place,
                           origin: locationService.coordinate ?? viewModel.searchCenter)
        }
        .onAppear {
            locationService.requestLocation()
        }
        .onDisappear {
            locationService.stop()
        }
        .onReceive(locationService.$coordinate) { coordinate in
            guard let coordinate = coordinate else { return }

            if pendingCenterOnUser {
                pendingCenterOnUser = false
                centerMap(on: coordinate, span: 0.02)
                if hasActiveSearch {
                    searchHere()
                }
                return
            }

            if !hasCenteredOnUser && selectedDistrict == nil && !hasActiveSearch {
                // 模拟器默认坐标常常在 Cupertino；不在香港就不要把地图带跑。
                if isInsideHongKong(coordinate) {
                    hasCenteredOnUser = true
                    centerMap(on: coordinate, span: 0.03)
                }
            }
        }
        .alert("需要定位权限", isPresented: $showLocationAlert) {
            Button("去设置") {
                locationService.openSettings()
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("开启定位后，才能用「我的位置」作为搜索起点和路线起点。")
        }
    }

    // MARK: - 地图

    private var mapArea: some View {
        ZStack(alignment: .top) {
            // 兼容 iOS 16 的旧 Map 写法：coordinateRegion + annotationItems。
            // 不要改成 Map(position:) / Marker，否则 Xcode 14 会报错。
            Map(coordinateRegion: $region,
                interactionModes: .all,
                showsUserLocation: locationService.isAuthorized,
                annotationItems: annotationPlaces) { place in
                MapAnnotation(coordinate: place.coordinate) {
                    PlaceAnnotationView(
                        place: place,
                        isSelected: selectedPlace?.id == place.id,
                        isFavourite: favourites.contains(place)
                    ) {
                        select(place)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    districtMenu
                    Spacer(minLength: 8)
                    if viewModel.isSearching {
                        searchingBadge
                    }
                }

                if shouldShowResearchPill {
                    researchPill
                }

                Spacer(minLength: 8)

                HStack(alignment: .bottom) {
                    Spacer()
                    VStack(spacing: 10) {
                        mapCircleButton("location.fill") {
                            centerOnUser()
                        }
                        mapCircleButton("arrow.triangle.2.circlepath") {
                            searchHere()
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    // MARK: - 侧栏 / 底栏

    private func panel(isSideBySide: Bool) -> some View {
        MapPanelView(viewModel: viewModel,
                     favourites: favourites,
                     origin: locationService.coordinate,
                     isSideBySide: isSideBySide,
                     selectedPlace: $selectedPlace,
                     panelMode: $panelMode,
                     searchFieldFocused: $searchFieldFocused,
                     onSearch: {
                         searchHere()
                     },
                     onSelect: { place in
                         select(place)
                     },
                     onRoute: { place in
                         routePlace = place
                     },
                     onLocate: {
                         centerOnUser()
                     })
    }

    private func panelHandle(availableHeight: CGFloat) -> some View {
        ZStack {
            Color.themeBg
            Capsule()
                .fill(Color.themeBorder.opacity(0.45))
                .frame(width: 40, height: 5)
        }
        .frame(height: 22)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    if dragStartFraction == nil {
                        dragStartFraction = mapFraction
                    }
                    let start = dragStartFraction ?? mapFraction
                    let delta = value.translation.height / max(availableHeight, 1)
                    mapFraction = min(max(start + delta, 0.28), 0.68)
                }
                .onEnded { _ in
                    dragStartFraction = nil
                    let snapPoints: [CGFloat] = [0.34, 0.44, 0.60]
                    let nearest = snapPoints.min {
                        abs($0 - mapFraction) < abs($1 - mapFraction)
                    } ?? mapFraction
                    withAnimation(.easeOut(duration: 0.2)) {
                        mapFraction = nearest
                    }
                }
        )
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.2)) {
                mapFraction = mapFraction > 0.5 ? 0.36 : 0.60
            }
        }
    }

    // MARK: - 地图浮层

    private var districtMenu: some View {
        Menu {
            Button {
                selectedDistrict = nil
                selectedPlace = nil
                if hasActiveSearch {
                    searchHere()
                }
            } label: {
                Label("全球 / 当前地图", systemImage: "globe")
            }

            Button {
                centerOnUser()
            } label: {
                Label("使用我的当前定位", systemImage: "location")
            }

            Divider()

            ForEach(hkDistricts) { district in
                Button {
                    chooseDistrict(district)
                } label: {
                    Text(district.name)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "map.fill")
                Text(selectedDistrict?.name ?? "全球")
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
            }
            .font(.system(.footnote, design: .rounded).weight(.bold))
            .foregroundColor(Color.themeText)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.themeCard.opacity(0.96))
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.themeBorder.opacity(0.7), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.10), radius: 4, y: 2)
        }
    }

    private var searchingBadge: some View {
        HStack(spacing: 6) {
            ProgressView()
                .scaleEffect(0.7)
            Text(viewModel.places.isEmpty ? "搜索中" : "已找到 \(viewModel.places.count) 个")
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.themeCard.opacity(0.96))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.themeBorder.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
    }

    private var researchPill: some View {
        Button {
            searchHere()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text("搜索此区域")
            }
            .font(.system(.footnote, design: .rounded).weight(.bold))
            .foregroundColor(Color.themeCard)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color.themeGreen)
            .cornerRadius(14)
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }

    private func mapCircleButton(_ systemName: String,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(Color.themeText)
                .frame(width: 44, height: 44)
                .background(Color.themeCard)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(Color.themeBorder, lineWidth: 1.5)
                )
                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 计算属性

    private var displayedPlaces: [MapPlace] {
        viewModel.displayedPlaces(origin: locationService.coordinate,
                                  favouriteIDs: favourites.ids)
    }

    /// 地图上同时显示搜索结果和收藏，收藏在没有搜索时也能看到。
    private var annotationPlaces: [MapPlace] {
        var seen = Set<String>()
        var result: [MapPlace] = []

        for place in displayedPlaces + favourites.places {
            if seen.insert(place.id).inserted {
                result.append(place)
            }
        }

        if let selectedPlace = selectedPlace, seen.insert(selectedPlace.id).inserted {
            result.append(selectedPlace)
        }

        return result
    }

    private var shouldShowResearchPill: Bool {
        guard viewModel.hasSearched, let center = viewModel.searchCenter else { return false }
        let moved = CLLocation(latitude: region.center.latitude,
                               longitude: region.center.longitude)
            .distance(from: CLLocation(latitude: center.latitude,
                                       longitude: center.longitude))
        return moved > 300
    }

    /// 搜索中（包括中心结果还没回来）也算 active，换地区时要让旧结果失效。
    private var hasActiveSearch: Bool {
        viewModel.hasSearched || viewModel.isSearching
    }

    private func panelWidth(for size: CGSize) -> CGFloat {
        min(400, max(330, size.width * 0.36))
    }

    private func mapHeight(for size: CGSize) -> CGFloat {
        let proposed = size.height * mapFraction
        return min(max(180, proposed), max(180, size.height - 260))
    }

    // MARK: - 交互

    private func searchHere() {
        searchFieldFocused = false
        selectedPlace = nil
        panelMode = .nearby
        viewModel.search(center: region.center)
    }

    private func select(_ place: MapPlace) {
        searchFieldFocused = false
        selectedPlace = place
        withAnimation(.easeInOut(duration: 0.3)) {
            region = MKCoordinateRegion(
                center: place.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
            )
        }
    }

    private func chooseDistrict(_ district: HKDistrict) {
        selectedDistrict = district
        selectedPlace = nil

        withAnimation(.easeInOut(duration: 0.35)) {
            region = MKCoordinateRegion(
                center: district.center,
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            )
        }

        if hasActiveSearch {
            searchHere()
        } else {
            viewModel.clearResults()
        }
    }

    private func centerOnUser() {
        if let coordinate = locationService.coordinate {
            selectedDistrict = nil
            hasCenteredOnUser = true
            centerMap(on: coordinate, span: 0.02)
            if hasActiveSearch {
                searchHere()
            }
        } else {
            if locationService.isDenied {
                showLocationAlert = true
            } else {
                pendingCenterOnUser = true
                locationService.requestLocation()
            }
        }
    }

    private func centerMap(on coordinate: CLLocationCoordinate2D, span: Double) {
        withAnimation(.easeInOut(duration: 0.4)) {
            region = MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
            )
        }
    }

    /// 粗略的香港范围，用来避免模拟器默认位置把地图带到美国。
    private func isInsideHongKong(_ coordinate: CLLocationCoordinate2D) -> Bool {
        coordinate.latitude > 22.10 &&
        coordinate.latitude < 22.60 &&
        coordinate.longitude > 113.80 &&
        coordinate.longitude < 114.50
    }
}

// MARK: - 地图标注

struct PlaceAnnotationView: View {
    let place: MapPlace
    let isSelected: Bool
    let isFavourite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        Circle()
                            .fill(isSelected ? Color.themeYellow : Color.themeCard)
                            .frame(width: isSelected ? 40 : 32,
                                   height: isSelected ? 40 : 32)
                            .overlay(
                                Circle()
                                    .stroke(isSelected ? Color.themeText : Color.themeBorder,
                                            lineWidth: isSelected ? 2.5 : 1.5)
                            )
                            .shadow(color: .black.opacity(0.16), radius: 3, y: 1)

                        Image(systemName: place.kind.symbolName)
                            .font(.system(size: isSelected ? 16 : 13, weight: .bold))
                            .foregroundColor(place.kind == .study ? Color.themeGreen : Color.themeText)
                    }

                    if isFavourite {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(Color.themeYellow)
                            .background(Color.themeCard.clipShape(Circle()))
                            .offset(x: 4, y: -4)
                    }
                }

                if isSelected {
                    Text(place.name)
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.themeCard)
                        .cornerRadius(7)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(Color.themeBorder, lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                        .frame(maxWidth: 150)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 顶部圆角工具

extension View {
    /// 只给部分角加圆角（iOS 16 没有 UnevenRoundedRectangle）。
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect,
                                byRoundingCorners: corners,
                                cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}
