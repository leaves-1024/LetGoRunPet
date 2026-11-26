//
//  MapModels.swift
//  LetGoRunPet
//
//  Map & Places 的数据模型、收藏存储、格式化工具。
//  兼容 iOS 16 / Xcode 14；不依赖 iOS 17 的 Map API。
//

import Foundation
import Combine
import CoreLocation
import MapKit

// MARK: - 地点类别

/// Map 里只有两类地点：自习点和食肆。原始值会写进收藏 JSON，改名要谨慎。
enum MapPlaceKind: String, Codable, CaseIterable, Identifiable {
    case study
    case food

    var id: String { rawValue }

    var title: String {
        switch self {
        case .study: return L10n.string("自修室")
        case .food: return L10n.string("食肆")
        }
    }

    /// 用在列表第二行的说明，避免用户以为「自修室」只包含图书馆。
    var subtitle: String {
        switch self {
        case .study: return L10n.string("图书馆 / 自修室")
        case .food: return L10n.string("餐厅 / 咖啡店 / 面包店")
        }
    }

    var symbolName: String {
        switch self {
        case .study: return "books.vertical.fill"
        case .food: return "fork.knife"
        }
    }

    /// 交给 MKLocalPointsOfInterestRequest 的筛选条件。
    /// 用 POI 类别而不是自然语言「餐厅」，结果更稳定。
    var categories: [MKPointOfInterestCategory] {
        switch self {
        case .study:
            // 公开、可用的自修空间以图书馆最準；大学/学校不再当预设。
            // 名称含「自修室」的社福/青年中心由 keyword request 补回。
            return [.library]
        case .food:
            return [.restaurant, .cafe, .bakery]
        }
    }

    var pointOfInterestFilter: MKPointOfInterestFilter {
        MKPointOfInterestFilter(including: categories)
    }
}

// MARK: - 顶部类别筛选

enum MapPlaceFilter: String, CaseIterable, Identifiable {
    case all
    case study
    case food

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L10n.string("全部")
        case .study: return L10n.string("自修室")
        case .food: return L10n.string("食肆")
        }
    }

    var symbolName: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .study: return "books.vertical.fill"
        case .food: return "fork.knife"
        }
    }

    var kinds: [MapPlaceKind] {
        switch self {
        case .all: return [.study, .food]
        case .study: return [.study]
        case .food: return [.food]
        }
    }

    var singleKind: MapPlaceKind? {
        switch self {
        case .all: return nil
        case .study: return .study
        case .food: return .food
        }
    }
}

// MARK: - 地点模型

/// 独立于队友的 SwiftData 模型：Map 只负责展示和收藏。
/// 以后要接数据层时，可以把 `MapPlace` 映射到 `Place` 表，而不用改 UI。
struct MapPlace: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var kind: MapPlaceKind
    var latitude: Double
    var longitude: Double
    var address: String?
    var phoneNumber: String?
    var websiteURL: String?
    /// 只给收藏地点用的个人笔记；Apple 搜索结果不会有。
    /// optional 让旧收藏 JSON（没有这两个 key）可以继续 decode。
    var note: String?
    var tags: [String]?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    var website: URL? {
        guard let websiteURL = websiteURL,
              let url = URL(string: websiteURL) else { return nil }
        return url
    }

    var phoneURL: URL? {
        guard let phoneNumber = phoneNumber else { return nil }
        let allowed = phoneNumber.filter { $0.isNumber || $0 == "+" }
        guard !allowed.isEmpty else { return nil }
        return URL(string: "tel://\(allowed)")
    }

    init(id: String,
         name: String,
         kind: MapPlaceKind,
         latitude: Double,
         longitude: Double,
         address: String? = nil,
         phoneNumber: String? = nil,
         websiteURL: String? = nil,
         note: String? = nil,
         tags: [String]? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.phoneNumber = phoneNumber
        self.websiteURL = websiteURL
        self.note = note
        self.tags = tags
    }

    /// 从 Apple 地图搜索结果生成。名称或坐标不合法时返回 nil，直接跳过。
    init?(mapItem: MKMapItem, kind: MapPlaceKind) {
        guard let rawName = mapItem.name else { return nil }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }

        // Apple 的 category 偶尔会和请求的 filter 不一致（例如资料错分类）。
        // 有 category 时再核对一次；名称明确是「自修室」的社福/青年中心例外。
        let isNamedStudyRoom = kind == .study && MapPlace.isStudyRoomName(name)
        if let category = mapItem.pointOfInterestCategory,
           !kind.categories.map({ $0.rawValue }).contains(category.rawValue),
           !isNamedStudyRoom {
            return nil
        }

        let placemark = mapItem.placemark
        let coordinate = placemark.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }

        self.id = MapPlace.makeID(name: name,
                                   latitude: coordinate.latitude,
                                   longitude: coordinate.longitude)
        self.name = name
        self.kind = kind
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.address = MapPlace.makeAddress(from: placemark)
        self.phoneNumber = mapItem.phoneNumber
        self.websiteURL = mapItem.url?.absoluteString
        self.note = nil
        self.tags = nil
    }

    /// 名称含这些关键字时，视为「自修室」，允许它不是 library category。
    /// 例如「天瑞女青自修室」可能是社福 / 青年中心，Apple 不会标成 library。
    static let studyRoomKeywords = [
        "自修室", "自習室", "自习室", "自修空间", "自习空间",
        "study room", "study space", "study lounge"
    ]

    static func isStudyRoomName(_ name: String) -> Bool {
        let lowered = name.lowercased()
        return studyRoomKeywords.contains { keyword in
            lowered.contains(keyword.lowercased())
        }
    }

    /// 稳定的收藏 ID：同名 + 同一位置（约 10 米精度）视为同一个地点。
    /// 旧版用 `UUID()`，每次搜索都会变，收藏自然对不上。
    static func makeID(name: String, latitude: Double, longitude: Double) -> String {
        let normalized = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: .current)
        let lat = (latitude * 10000).rounded() / 10000
        let lng = (longitude * 10000).rounded() / 10000
        return normalized + "|" + String(format: "%.4f", lat) + "|" + String(format: "%.4f", lng)
    }

    private static func makeAddress(from placemark: MKPlacemark) -> String? {
        if let title = placemark.title?.trimmingCharacters(in: .whitespacesAndNewlines),
           !title.isEmpty {
            return title
        }

        let parts = [
            placemark.thoroughfare,
            placemark.subLocality,
            placemark.locality,
            placemark.administrativeArea
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// 同一个地点可能同时出现在中心搜索和分块搜索里。
    /// 保留信息更完整的那一份（例如电话、网址只在其中一次请求里出现）。
    func merged(with other: MapPlace) -> MapPlace {
        var result = self
        if (result.address ?? "").isEmpty, let address = other.address, !address.isEmpty {
            result.address = address
        }
        if result.phoneNumber == nil || result.phoneNumber?.isEmpty == true {
            result.phoneNumber = other.phoneNumber
        }
        if result.websiteURL == nil || result.websiteURL?.isEmpty == true {
            result.websiteURL = other.websiteURL
        }
        if result.note == nil || result.note?.isEmpty == true {
            result.note = other.note
        }
        if (result.tags ?? []).isEmpty {
            result.tags = other.tags
        }
        return result
    }

    func distance(from coordinate: CLLocationCoordinate2D) -> CLLocationDistance {
        location.distance(from: CLLocation(latitude: coordinate.latitude,
                                           longitude: coordinate.longitude))
    }
}

// MARK: - 收藏存储

/// 用 UserDefaults + JSON 存收藏，不碰队友的 SwiftData 数据层。
/// v1 足够用；以后要跨设备同步，再换成 SwiftData / CloudKit。
extension Notification.Name {
    /// 「删除我的数据」清掉收藏键之后发出来，让地图页重新读一次。
    static let mapFavouritesCleared = Notification.Name("letgorunpet.map.favouritesCleared")
}

final class MapFavouritesStore: ObservableObject {
    @Published private(set) var places: [MapPlace] = []

    private let storageKey = "letgorunpet.map.favourites.v1"
    private let defaults: UserDefaults
    private var clearObserver: NSObjectProtocol?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
        // 收藏是删了键就算清空，但本对象把数据缓存在内存里；
        // 不跟着通知重读，就会出现「删了数据、收藏页却还是旧的，重启才干净」。
        clearObserver = NotificationCenter.default.addObserver(
            forName: .mapFavouritesCleared,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.load()
        }
    }

    deinit {
        if let clearObserver {
            NotificationCenter.default.removeObserver(clearObserver)
        }
    }

    var ids: Set<String> {
        Set(places.map { $0.id })
    }

    func contains(_ place: MapPlace) -> Bool {
        places.contains(where: { $0.id == place.id })
    }

    func contains(id: String) -> Bool {
        places.contains(where: { $0.id == id })
    }

    func place(withID id: String) -> MapPlace? {
        places.first(where: { $0.id == id })
    }

    func toggle(_ place: MapPlace) {
        if let index = places.firstIndex(where: { $0.id == place.id }) {
            places.remove(at: index)
        } else {
            places.insert(place, at: 0)
        }
        save()
    }

    /// 收藏已存在时用最新数据覆盖（地址、电话可能变），但保留个人笔记。
    func add(_ place: MapPlace) {
        if let index = places.firstIndex(where: { $0.id == place.id }) {
            var updated = place
            updated.note = places[index].note
            updated.tags = places[index].tags
            places[index] = updated
        } else {
            places.insert(place, at: 0)
        }
        save()
    }

    /// 只更新收藏地点的个人笔记 / 标签，不改 Apple 的地点资料。
    func updatePersonalInfo(for place: MapPlace, note: String, tags: [String]) {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedTags = cleaned(tags)

        if let index = places.firstIndex(where: { $0.id == place.id }) {
            places[index].note = trimmedNote.isEmpty ? nil : trimmedNote
            places[index].tags = cleanedTags.isEmpty ? nil : cleanedTags
        } else {
            var copy = place
            copy.note = trimmedNote.isEmpty ? nil : trimmedNote
            copy.tags = cleanedTags.isEmpty ? nil : cleanedTags
            places.insert(copy, at: 0)
        }
        save()
    }

    func remove(_ place: MapPlace) {
        places.removeAll(where: { $0.id == place.id })
        save()
    }

    /// 不依赖 SwiftUI 的 `remove(atOffsets:)`，方便以后复用到其他界面。
    func remove(atOffsets offsets: IndexSet) {
        places = places.enumerated()
            .filter { !offsets.contains($0.offset) }
            .map { $0.element }
        save()
    }

    private func load() {
        guard let data = defaults.data(forKey: storageKey) else {
            // 键被删掉（删除我的数据）时必须清空，否则内存里还留着旧收藏。
            places = []
            return
        }
        guard let decoded = try? JSONDecoder().decode([MapPlace].self, from: data) else {
            // 旧版本数据损坏时不要让 App 崩溃，直接当作空收藏。
            places = []
            return
        }
        // 去掉可能存在的重复 ID。
        var seen = Set<String>()
        places = decoded.filter { seen.insert($0.id).inserted }
    }

    private func cleaned(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tag in tags {
            let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if seen.insert(trimmed).inserted {
                result.append(trimmed)
            }
        }
        return result
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(places) else { return }
        defaults.set(data, forKey: storageKey)
    }
}

// MARK: - 文案格式化

enum MapFormat {
    static func distance(_ meters: CLLocationDistance?) -> String {
        guard let meters = meters, meters.isFinite, meters >= 0 else { return L10n.string("距离未知") }
        if meters < 1000 {
            return "\(Int(meters.rounded())) m"
        }
        return String(format: "%.1f km", meters / 1000)
    }

    static func travelTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return L10n.string("时间未知") }
        let minutes = max(1, Int((seconds / 60).rounded()))
        if minutes < 60 {
            return L10n.format("%@ 分钟", "\(minutes)")
        }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0
            ? L10n.format("%@ 小时", "\(hours)")
            : L10n.format("%@ 小时 %@ 分钟", "\(hours)", "\(remainder)")
    }

    static func count(_ count: Int) -> String {
        L10n.format("%@ 个", "\(count)")
    }
}
