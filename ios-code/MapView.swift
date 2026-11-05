import SwiftUI
import MapKit
import CoreLocation
import UIKit

// 1. 定位管理：复用 ios-code/LocationManager.swift（避免 duplicate declaration）

// 2. 地点模型
struct NearbySpot: Identifiable {
    let id = UUID()
    let name: String
    let coordinate: CLLocationCoordinate2D
    let category: String
    var isFavourite: Bool = false
}

// 3. 香港18区数据
struct District: Identifiable {
    let id = UUID()
    let name: String
    let center: CLLocationCoordinate2D
}

let hkDistricts: [District] = [
    District(name: "中西区", center: CLLocationCoordinate2D(latitude: 22.286, longitude: 114.150)),
    District(name: "湾仔区", center: CLLocationCoordinate2D(latitude: 22.276, longitude: 114.173)),
    District(name: "东区", center: CLLocationCoordinate2D(latitude: 22.284, longitude: 114.224)),
    District(name: "南区", center: CLLocationCoordinate2D(latitude: 22.248, longitude: 114.155)),
    District(name: "油尖旺区", center: CLLocationCoordinate2D(latitude: 22.312, longitude: 114.170)),
    District(name: "深水埗区", center: CLLocationCoordinate2D(latitude: 22.331, longitude: 114.162)),
    District(name: "九龙城区", center: CLLocationCoordinate2D(latitude: 22.328, longitude: 114.191)),
    District(name: "黄大仙区", center: CLLocationCoordinate2D(latitude: 22.342, longitude: 114.199)),
    District(name: "观塘区", center: CLLocationCoordinate2D(latitude: 22.314, longitude: 114.222)),
    District(name: "荃湾区", center: CLLocationCoordinate2D(latitude: 22.371, longitude: 114.113)),
    District(name: "屯门区", center: CLLocationCoordinate2D(latitude: 22.392, longitude: 113.972)),
    District(name: "元朗区", center: CLLocationCoordinate2D(latitude: 22.444, longitude: 114.027)),
    District(name: "北区", center: CLLocationCoordinate2D(latitude: 22.502, longitude: 114.128)),
    District(name: "大埔区", center: CLLocationCoordinate2D(latitude: 22.450, longitude: 114.167)),
    District(name: "沙田区", center: CLLocationCoordinate2D(latitude: 22.385, longitude: 114.195)),
    District(name: "西贡区", center: CLLocationCoordinate2D(latitude: 22.382, longitude: 114.271)),
    District(name: "葵青区", center: CLLocationCoordinate2D(latitude: 22.363, longitude: 114.139)),
    District(name: "离岛区", center: CLLocationCoordinate2D(latitude: 22.261, longitude: 113.950))
]

// 4. 主页面
struct MapView: View {
    @StateObject private var locationManager = LocationManager()
    
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 22.3193, longitude: 114.1694),
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )
    
    @State private var spots: [NearbySpot] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var favouriteSpots: [NearbySpot] = []
    @State private var showFavourites = false
    @State private var selectedDistrict: District? = nil
    @State private var selectedSpot: NearbySpot? = nil
    @State private var searchRadius: Double = 3.0
    @State private var searchText: String = ""

    var body: some View {
        ZStack(alignment: .top) {
            // 地图
            Map(coordinateRegion: $region, showsUserLocation: false, annotationItems: spots) { spot in
                MapAnnotation(coordinate: spot.coordinate) {
                    Button(action: {
                        withAnimation {
                            region = MKCoordinateRegion(center: spot.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01))
                            selectedSpot = spot
                        }
                    }) {
                        VStack(spacing: 2) {
                            Image(systemName: spot.category.contains("食") ? "fork.knife.circle.fill" : "books.vertical.circle.fill")
                                .font(.title)
                                .foregroundColor(spot.isFavourite ? Color.themeYellow : Color.themeGreen)
                                .shadow(radius: 2)
                            
                            if selectedSpot?.id == spot.id {
                                Text(spot.name)
                                    .font(.caption2.bold())
                                    .foregroundColor(Color.themeText)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.themeCard)
                                    .cornerRadius(6)
                                    .shadow(radius: 2)
                            }
                        }
                    }
                }
            }
            .ignoresSafeArea()

            // 🌟 中央的小人（中心点图钉）
            VStack {
                Spacer()
                Image(systemName: "figure.walk.circle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(Color.themeGreen)
                    .shadow(radius: 4)
                    .offset(y: -20)
                Spacer()
            }
            .allowsHitTesting(false) // 让小人穿透，不影响地图拖动

            // 顶部控制区
            VStack(spacing: 10) {
                // 搜索框
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(Color.themeBorder)
                    TextField("搜索特定地点（如：寿司、自修室）", text: $searchText)
                        .font(.system(.subheadline, design: .rounded))
                        .submitLabel(.search)
                        .onSubmit {
                            if !searchText.isEmpty { searchTextLocation(query: searchText) }
                        }
                    
                    if !searchText.isEmpty {
                        Button(action: { searchText = "" }) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                        }
                    }
                }
                .padding(12)
                .background(Color.themeCard)
                .cornerRadius(16)
                .padding(.horizontal, 20)
                .shadow(radius: 2)
                .padding(.top, 50)

                HStack {
                    // 地区快捷选择
                    Menu {
                        Button("使用我的当前定位", action: {
                            selectedDistrict = nil
                            selectedSpot = nil
                            if let userLoc = locationManager.coordinate {
                                withAnimation {
                                    region = MKCoordinateRegion(center: userLoc, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
                                }
                            }
                        })
                        Divider()
                        ForEach(hkDistricts) { district in
                            Button(district.name) {
                                selectedDistrict = district
                                selectedSpot = nil
                                withAnimation {
                                    region = MKCoordinateRegion(center: district.center, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
                                }
                                spots = []
                                hasSearched = false
                            }
                        }
                    } label: {
                        HStack {
                            Image(systemName: "map")
                            Text(selectedDistrict?.name ?? "我的定位")
                            Image(systemName: "chevron.down")
                        }
                        .font(.system(.footnote, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.themeCard)
                        .cornerRadius(14)
                        .shadow(radius: 2)
                    }
                    
                    Spacer()
                    
                    // 半径选择
                    Menu {
                        Button("1 公里内") { searchRadius = 1.0 }
                        Button("3 公里内") { searchRadius = 3.0 }
                        Button("5 公里内") { searchRadius = 5.0 }
                        Button("10 公里内") { searchRadius = 10.0 }
                    } label: {
                        HStack {
                            Image(systemName: "scope")
                            Text(String(format: "%.0f km", searchRadius))
                        }
                        .font(.system(.footnote, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.themeCard)
                        .cornerRadius(14)
                        .shadow(radius: 2)
                    }
                    
                    // 收藏夹
                    Button(action: { showFavourites = true }) {
                        Image(systemName: "star.fill")
                            .foregroundColor(Color.themeYellow)
                            .padding(8)
                            .background(Color.themeCard)
                            .clipShape(Circle())
                            .shadow(radius: 2)
                    }
                }
                .padding(.horizontal, 20)

                // 快捷搜索按钮
                HStack(spacing: 12) {
                    Button(action: { searchCategory(category: "study") }) {
                        HStack {
                            Image(systemName: "books.vertical.fill")
                            Text("找自修室")
                        }
                        .font(.system(.footnote, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.themeGreen)
                        .cornerRadius(14)
                        .shadow(radius: 2)
                    }
                    
                    Button(action: { searchCategory(category: "food") }) {
                        HStack {
                            Image(systemName: "fork.knife")
                            Text("找食肆")
                        }
                        .font(.system(.footnote, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.themeYellow)
                        .cornerRadius(14)
                        .shadow(radius: 2)
                    }
                }
                
                if isSearching {
                    ProgressView("正在搜索...")
                        .padding(8)
                        .background(Color.themeCard)
                        .cornerRadius(12)
                }
                
                if hasSearched && spots.isEmpty && !isSearching {
                    Text("小人附近没找到相关地点\n试试拖动地图换个地方 😊")
                        .multilineTextAlignment(.center)
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.7))
                        .padding()
                        .background(Color.themeCard)
                        .cornerRadius(12)
                }
                
                Spacer()
            }

            // 底部上下滑动的列表
            if !spots.isEmpty {
                VStack {
                    Spacer()
                    
                    VStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.gray.opacity(0.3))
                            .frame(width: 40, height: 5)
                            .padding(.top, 8)
                            .frame(maxWidth: .infinity)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("搜索结果 (\(spots.count))")
                                    .font(.headline)
                                Spacer()
                                Text("上下滑动查看")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            // 🌟 如果达到 25 个，就明确告诉用户这是上限，并给出建议
                            if spots.count >= 25 {
                                Text("已达到系统上限。没看到想找的？请拖拽地图或在上方输入具体店名。")
                                    .font(.caption2)
                                    .foregroundColor(Color.themeText.opacity(0.7))
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)

                        
                        ScrollView(.vertical, showsIndicators: true) {
                            LazyVStack(spacing: 12) {
                                ForEach(spots) { spot in
                                    Button(action: {
                                        withAnimation {
                                            region = MKCoordinateRegion(center: spot.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01))
                                            selectedSpot = spot
                                        }
                                    }) {
                                        HStack {
                                            Image(systemName: spot.category.contains("食") ? "fork.knife" : "books.vertical")
                                                .foregroundColor(Color.themeGreen)
                                                .font(.title2)
                                                .frame(width: 30)
                                            
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(spot.name)
                                                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                                                    .foregroundColor(Color.themeText)
                                                    .lineLimit(1)
                                                Text(spot.category)
                                                    .font(.caption)
                                                    .foregroundColor(Color.themeText.opacity(0.6))
                                            }
                                            
                                            Spacer()
                                            
                                            Button(action: { toggleFavourite(for: spot) }) {
                                                Image(systemName: spot.isFavourite ? "star.fill" : "star")
                                                    .foregroundColor(Color.themeYellow)
                                                    .font(.title3)
                                                    .padding(8)
                                            }
                                        }
                                        .padding(12)
                                        .background(Color.themeCard)
                                        .cornerRadius(16)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .stroke(selectedSpot?.id == spot.id ? Color.themeGreen : Color.themeBorder, lineWidth: 2)
                                        )
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 20)
                        }
                        .frame(height: 250)
                    }
                    .background(Color.themeBg.opacity(0.95))
                    .cornerRadius(24, corners: [.topLeft, .topRight])
                    .shadow(color: .black.opacity(0.1), radius: 10, y: -5)
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .sheet(isPresented: $showFavourites) {
            FavouriteListView(favourites: $favouriteSpots) { spot in
                withAnimation {
                    region = MKCoordinateRegion(center: spot.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01))
                    selectedSpot = spot
                }
                showFavourites = false
            }
        }
        .onAppear {
            locationManager.requestPermission()
            locationManager.startUpdating()
        }
        .onReceive(locationManager.$coordinate) { location in
            if let location = location, selectedDistrict == nil, spots.isEmpty {
                withAnimation {
                    region = MKCoordinateRegion(center: location, span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02))
                }
            }
        }
    }
    
    private func toggleFavourite(for spot: NearbySpot) {
        if let index = spots.firstIndex(where: { $0.id == spot.id }) {
            spots[index].isFavourite.toggle()
            let isFav = spots[index].isFavourite
            if isFav {
                favouriteSpots.append(spots[index])
            } else {
                favouriteSpots.removeAll(where: { $0.id == spot.id })
            }
        }
    }
    
    // 🌟 核心逻辑：以小人脚下为中心搜索
    private func searchCategory(category: String) {
        let center = region.center
        
        isSearching = true
        hasSearched = false
        selectedSpot = nil
        
        let spanDelta = (searchRadius / 111.0) * 2.0
        let request = MKLocalSearch.Request()
        request.region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: spanDelta, longitudeDelta: spanDelta))
        
        // 🌟 修复了这里：去掉了小学，加入了文字辅助
        if category == "food" {
            request.naturalLanguageQuery = "餐厅"
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.restaurant, .cafe, .bakery])
        } else {
            request.naturalLanguageQuery = "图书馆"
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.library, .university])
        }
        
        let search = MKLocalSearch(request: request)
        search.start { response, error in
            DispatchQueue.main.async {
                self.isSearching = false
                self.hasSearched = true
                if let items = response?.mapItems {
                    self.spots = items.map {
                        let name = $0.name ?? "未知地点"
                        let isFav = self.favouriteSpots.contains(where: { $0.name == name })
                        let typeName = category == "food" ? "食肆" : "图书馆/自修室"
                        return NearbySpot(name: name, coordinate: $0.placemark.coordinate, category: typeName, isFavourite: isFav)
                    }
                }
            }
        }
    }
    
    private func searchTextLocation(query: String) {
        let center = region.center
        
        isSearching = true
        hasSearched = false
        selectedSpot = nil
        
        let spanDelta = (searchRadius / 111.0) * 2.0
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: spanDelta, longitudeDelta: spanDelta))
        
        let search = MKLocalSearch(request: request)
        search.start { response, error in
            DispatchQueue.main.async {
                self.isSearching = false
                self.hasSearched = true
                if let items = response?.mapItems {
                    self.spots = items.map {
                        let name = $0.name ?? "未知地点"
                        let isFav = self.favouriteSpots.contains(where: { $0.name == name })
                        return NearbySpot(name: name, coordinate: $0.placemark.coordinate, category: "搜索: \(query)", isFavourite: isFav)
                    }
                }
            }
        }
    }
}

// 5. 收藏夹列表界面
struct FavouriteListView: View {
    @Binding var favourites: [NearbySpot]
    var onSelect: (NearbySpot) -> Void
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationView {
            ZStack {
                Color.themeBg.ignoresSafeArea()
                if favourites.isEmpty {
                    Text("还没有收藏任何地点\n去地图上搜搜看吧！")
                        .multilineTextAlignment(.center)
                        .foregroundColor(Color.themeText.opacity(0.6))
                } else {
                    List {
                        ForEach(favourites) { spot in
                            Button(action: { onSelect(spot) }) {
                                HStack {
                                    Image(systemName: spot.category.contains("食") ? "fork.knife" : "books.vertical")
                                        .foregroundColor(Color.themeGreen)
                                    VStack(alignment: .leading) {
                                        Text(spot.name).font(.headline).foregroundColor(Color.themeText)
                                        Text(spot.category).font(.caption).foregroundColor(.gray)
                                    }
                                    Spacer()
                                    Image(systemName: "location.fill")
                                        .foregroundColor(Color.themeYellow)
                                }
                            }
                            .listRowBackground(Color.themeCard)
                        }
                        .onDelete { indexSet in
                            favourites.remove(atOffsets: indexSet)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("我的收藏")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}
struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners
    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}
