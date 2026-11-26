
//
//  PlaceSearchService.swift
//  LetGoRunPet
//
//  Apple 的 MKLocalSearch 单次最多返回约 25 个结果。
//  这里把搜索范围切成 3×3 个小块分别请求，再按「名称 + 坐标」去重合并，
//  所以列表可以一次显示远多于 25 个地点。
//

import Foundation
import CoreLocation
import MapKit

// MARK: - 查询参数

struct PlaceSearchQuery {
    let center: CLLocationCoordinate2D
    let radius: CLLocationDistance
    let filter: MapPlaceFilter
    let keyword: String
}

// MARK: - 分块

struct PlaceSearchTile: Hashable {
    let center: CLLocationCoordinate2D
    let radius: CLLocationDistance
    let depth: Int

    var id: String {
        String(format: "%.5f|%.5f|%.0f|%d",
               center.latitude,
               center.longitude,
               radius,
               depth)
    }

    static func == (lhs: PlaceSearchTile, rhs: PlaceSearchTile) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - 搜索结果

struct PlaceSearchOutcome {
    let places: [MapPlace]
    let saturatedTiles: [PlaceSearchTile]
    let canLoadMore: Bool
}

enum MapSearchError: LocalizedError, Equatable {
    case allRequestsFailed
    case rateLimited

    var errorDescription: String? {
        switch self {
        case .allRequestsFailed:
            return L10n.string("搜索失败，请检查网络后重试。")
        case .rateLimited:
            // Apple 的 GeoServices 有未公开限流（>50 次/分钟会回 GEOErrorDomain -3），
            // 这时候说「检查网络」会误导用户。
            return L10n.string("Apple 地圖暫時限流，請等一分鐘再試。")
        }
    }
}

// MARK: - 搜索服务

final class PlaceSearchService {
    private static let maxDepth = 2

    /// 同时进行的 MKLocalSearch 上限。
    /// Apple 对 MKLocalSearch 有未公开的限流：一次把 20+（「加载更多」时甚至 70+）个请求
    /// 全部并发发出去，失败率会明显上升，也费电。这里改成「一批一批」跑。
    private let maxConcurrentRequests = 5

    /// Apple GeoServices 限流标记（GEOErrorDomain -3）：一次搜索里只要撞到，就把整次失败报成「限流」。
    private let throttleLock = NSLock()
    private var throttledFlag = false

    var didThrottle: Bool {
        throttleLock.lock()
        defer { throttleLock.unlock() }
        return throttledFlag
    }

    func markThrottled() {
        throttleLock.lock()
        throttledFlag = true
        throttleLock.unlock()
    }

    func resetThrottleFlag() {
        throttleLock.lock()
        throttledFlag = false
        throttleLock.unlock()
    }

    /// Apple 的限流错误：domain GEOErrorDomain / code -3，或者文案里带 Throttled / 50 requests。
    static func isThrottled(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == "GEOErrorDomain" && nsError.code == -3 { return true }
        // MapKit 自己也有一个「请求被限流」的码：MKErrorDomain 3 = loadingThrottled。
        if nsError.domain == "MKErrorDomain" && nsError.code == 3 { return true }
        let text = nsError.localizedDescription.lowercased()
        return text.contains("throttl") || text.contains("more than 50 requests")
    }

    private let batchQueue = DispatchQueue(label: "letgorunpet.map.search.batches")
    /// 所有可變狀態（世代）都由這個串行佇列保護，避免兩把鎖的鎖序問題。
    private let syncQueue = DispatchQueue(label: "letgorunpet.map.search.sync")

    private let registryLock = NSLock()
    private var activeSearches: [MKLocalSearch] = []

    /// 取消世代：cancelAll() 之後 +1；還在跑的舊批次看到世代變了就停，
    /// 不要繼續把剩下的批次發出去（否則換地區／離開頁面後還會白燒 Apple 配額）。
    private var generation: Int = 0

    private func nextGeneration() -> Int {
        syncQueue.sync {
            generation += 1
            return generation
        }
    }

    private func currentGeneration() -> Int {
        syncQueue.sync { generation }
    }

    private func isCurrent(_ value: Int) -> Bool {
        syncQueue.sync { generation == value }
    }

    /// 正在跑的请求数（调试 / 测试用）。
    var activeRequestCount: Int {
        registryLock.lock()
        defer { registryLock.unlock() }
        return activeSearches.count
    }

    /// 换搜索、换地区、离开页面时调用，把还没回来的请求全部取消，避免旧结果／配额浪费。
    /// 同时让世代 +1，正在分批推进的 execute() 会在下一批前停下来。
    func cancelAll() {
        _ = nextGeneration()

        registryLock.lock()
        let searches = activeSearches
        activeSearches.removeAll()
        registryLock.unlock()

        searches.forEach { $0.cancel() }
    }

    private func register(_ search: MKLocalSearch) {
        registryLock.lock()
        activeSearches.append(search)
        registryLock.unlock()
    }

    /// 请求结束（成功、失败或取消）就从注册表移除，否则 MKLocalSearch 会一直累积。
    private func unregister(_ search: MKLocalSearch) {
        registryLock.lock()
        activeSearches.removeAll { $0 === search }
        registryLock.unlock()
    }

    func search(_ query: PlaceSearchQuery,
                partial: @escaping ([MapPlace]) -> Void,
                completion: @escaping (Result<PlaceSearchOutcome, Error>) -> Void) {
        let kinds = query.filter.kinds
        let coreTiles = [PlaceSearchTile(center: query.center,
                                         radius: query.radius,
                                         depth: 0)]
        let gridTiles = Self.makeGrid(center: query.center,
                                      radius: query.radius,
                                      depth: 1)

        run(tiles: coreTiles, kinds: kinds, query: query, existing: []) { coreResult in
            switch coreResult {
            case .success(let coreOutcome):
                partial(coreOutcome.places)
                self.run(tiles: gridTiles,
                         kinds: kinds,
                         query: query,
                         existing: coreOutcome.places,
                         completion: completion)
            case .failure:
                self.run(tiles: gridTiles,
                         kinds: kinds,
                         query: query,
                         existing: [],
                         completion: completion)
            }
        }
    }

    func loadMore(from tiles: [PlaceSearchTile],
                  query: PlaceSearchQuery,
                  existing: [MapPlace],
                  completion: @escaping (Result<PlaceSearchOutcome, Error>) -> Void) {
        let nextTiles = tiles
            .filter { $0.depth < PlaceSearchService.maxDepth }
            .flatMap { Self.makeQuadrants(around: $0) }

        guard !nextTiles.isEmpty else {
            completion(.success(PlaceSearchOutcome(places: existing,
                                                   saturatedTiles: [],
                                                   canLoadMore: false)))
            return
        }

        run(tiles: nextTiles,
            kinds: query.filter.kinds,
            query: query,
            existing: existing,
            completion: completion)
    }

    /// 关键字全港兜底：附近（默认 3km）没有结果时，再用香港全域搜一次。
    /// 只发少量请求（每个类别 1 个）、不分块，成本很低；
    /// 目的是满足「知道名字就该搜得到」，而不是把全港地点都拉一遍。
    /// completion 的第二個參數是「全部請求都失敗」：
    /// 讓呼叫端能分辨「真的查無此地」與「網絡／服務不可用」，不要一律報找不到。
    func searchWholeHongKong(keyword: String,
                             filter: MapPlaceFilter,
                             completion: @escaping ([MapPlace], Bool) -> Void) {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion([], false)
            return
        }

        let center = CLLocationCoordinate2D(latitude: 22.35, longitude: 114.15)
        let region = MKCoordinateRegion(center: center,
                                        latitudinalMeters: 60_000,
                                        longitudinalMeters: 60_000)

        var searches: [(search: MKLocalSearch, kind: MapPlaceKind)] = []
        for kind in filter.kinds {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = trimmed
            request.region = region
            // 用户直接搜「自修室」时，不要用 library filter 把它滤掉。
            if !(kind == .study && MapPlace.isStudyRoomName(trimmed)) {
                request.pointOfInterestFilter = kind.pointOfInterestFilter
            }
            searches.append((MKLocalSearch(request: request), kind))
        }

        guard !searches.isEmpty else {
            completion([], false)
            return
        }

        let group = DispatchGroup()
        let lock = NSLock()
        var collected: [MapPlace] = []
        var failures = 0
        var throttled = false

        for item in searches {
            group.enter()
            register(item.search)
            item.search.start { [weak self] response, error in
                if let mapItems = response?.mapItems {
                    let places = mapItems.compactMap { MapPlace(mapItem: $0, kind: item.kind) }
                    lock.lock()
                    collected.append(contentsOf: places)
                    lock.unlock()
                } else if let error = error {
                    lock.lock()
                    failures += 1
                    if Self.isThrottled(error) { self?.markThrottled() }
                    lock.unlock()
                } else if response == nil {
                    lock.lock()
                    failures += 1
                    lock.unlock()
                }
                self?.unregister(item.search)
                group.leave()
            }
        }

        group.notify(queue: .main) {
            var seen = Set<String>()
            let unique = collected.filter { seen.insert($0.id).inserted }
            completion(unique, unique.isEmpty && failures == searches.count)
        }
    }
}

// MARK: - 请求执行

/// 一次待执行的请求（地点类别 + 分块 + 已经建好的 MKLocalSearch）。
struct RequestItem {
    let search: MKLocalSearch
    let kind: MapPlaceKind
    let tile: PlaceSearchTile
    /// keyword request 用：只收名称含「自修室 / study room」的结果。
    var requiresStudyRoomName = false
}

/// 并发结果的收集器：多个 MKLocalSearch 的回调在各自队列回来，统一在这里加锁合并。
final class SearchCollector {
    private let lock = NSLock()
    private var placesByID: [String: MapPlace]
    private var saturated: Set<PlaceSearchTile> = []
    private var failures = 0

    init(existing: [MapPlace]) {
        var dictionary: [String: MapPlace] = [:]
        for place in existing {
            if let old = dictionary[place.id] {
                dictionary[place.id] = old.merged(with: place)
            } else {
                dictionary[place.id] = place
            }
        }
        self.placesByID = dictionary
    }

    func consume(response: MKLocalSearch.Response?,
                 item: RequestItem,
                 query: PlaceSearchQuery) {
        var received: [MapPlace] = []
        var failed = false
        var hitLimit = false

        if let mapItems = response?.mapItems {
            hitLimit = mapItems.count >= 24
            for mapItem in mapItems {
                if item.requiresStudyRoomName {
                    guard let name = mapItem.name,
                          MapPlace.isStudyRoomName(name) else { continue }
                }
                guard let place = MapPlace(mapItem: mapItem, kind: item.kind) else { continue }
                guard place.distance(from: query.center) <= query.radius * 1.05 else { continue }
                received.append(place)
            }
        } else {
            failed = true
        }

        lock.lock()
        for place in received {
            if let old = placesByID[place.id] {
                placesByID[place.id] = old.merged(with: place)
            } else {
                placesByID[place.id] = place
            }
        }
        if hitLimit && !item.requiresStudyRoomName {
            saturated.insert(item.tile)
        }
        if failed {
            failures += 1
        }
        lock.unlock()
    }

    var places: [MapPlace] {
        lock.lock()
        defer { lock.unlock() }
        return Array(placesByID.values)
    }

    var saturatedTiles: [PlaceSearchTile] {
        lock.lock()
        defer { lock.unlock() }
        return Array(saturated)
    }

    var failureCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return failures
    }

}

private extension PlaceSearchService {

    func makeRequests(tiles: [PlaceSearchTile],
                      kinds: [MapPlaceKind],
                      query: PlaceSearchQuery) -> [RequestItem] {
        let keyword = query.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        var items: [RequestItem] = []

        for tile in tiles {
            for kind in kinds {
                // 🌟 这里改好了：不再报类型冲突错误
                let search: MKLocalSearch
                var wantsStudyRoomName = false

                if keyword.isEmpty {
                    let poiRequest = MKLocalPointsOfInterestRequest(center: tile.center,
                                                                    radius: tile.radius)
                    poiRequest.pointOfInterestFilter = kind.pointOfInterestFilter
                    search = MKLocalSearch(request: poiRequest)
                } else {
                    let textRequest = MKLocalSearch.Request()
                    textRequest.naturalLanguageQuery = keyword
                    textRequest.region = MKCoordinateRegion(
                        center: tile.center,
                        latitudinalMeters: tile.radius * 2,
                        longitudinalMeters: tile.radius * 2
                    )

                    // 用户直接搜「自修室」时，不要用 library filter 把它滤掉。
                    wantsStudyRoomName = kind == .study && MapPlace.isStudyRoomName(keyword)
                    if !wantsStudyRoomName {
                        textRequest.pointOfInterestFilter = kind.pointOfInterestFilter
                    }
                    search = MKLocalSearch(request: textRequest)
                }

                items.append(RequestItem(search: search,
                                         kind: kind,
                                         tile: tile,
                                         requiresStudyRoomName: wantsStudyRoomName))
            }
        }

        // 空关键字时，额外补一个「自修室」/「study room」的 text search。
        // 天瑞女青自修室这类社福/青年中心不是 library category，只能靠名称找。
        if keyword.isEmpty && kinds.contains(.study) {
            let span = max(query.radius * 2, 2500)
            let region = MKCoordinateRegion(center: query.center,
                                            latitudinalMeters: span,
                                            longitudinalMeters: span)

            for text in [L10n.string("自修室"), "study room"] {
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = text
                request.region = region
                let search = MKLocalSearch(request: request)
                let tile = PlaceSearchTile(center: query.center,
                                           radius: query.radius,
                                           depth: 0)
                items.append(RequestItem(search: search,
                                         kind: .study,
                                         tile: tile,
                                         requiresStudyRoomName: true))
            }
        }

        return items
    }

    func run(tiles: [PlaceSearchTile],
             kinds: [MapPlaceKind],
             query: PlaceSearchQuery,
             existing: [MapPlace],
             completion: @escaping (Result<PlaceSearchOutcome, Error>) -> Void) {
        let items = makeRequests(tiles: tiles, kinds: kinds, query: query)

        guard !items.isEmpty else {
            completion(.success(PlaceSearchOutcome(places: existing,
                                                   saturatedTiles: [],
                                                   canLoadMore: false)))
            return
        }

        let collector = SearchCollector(existing: existing)
        let runGeneration = currentGeneration()

        // 整段放进后台串行队列：分批推进，同时最多 maxConcurrentRequests 个请求在路上。
        batchQueue.async { [weak self] in
            self?.execute(items: items,
                          from: 0,
                          collector: collector,
                          query: query,
                          generation: runGeneration) {
                let allPlaces = collector.places

                if allPlaces.isEmpty && collector.failureCount == items.count {
                    // 是被 Apple 限流还是真的连不上？前者要说清楚，不然用户只会一直重试。
                    let throttled = self?.didThrottle ?? false
                    self?.resetThrottleFlag()
                    let error: MapSearchError = throttled ? .rateLimited : .allRequestsFailed
                    DispatchQueue.main.async { completion(.failure(error)) }
                    return
                }

                let saturatedTiles = collector.saturatedTiles
                let canLoadMore = saturatedTiles.contains { $0.depth < PlaceSearchService.maxDepth }
                let outcome = PlaceSearchOutcome(places: allPlaces,
                                                 saturatedTiles: saturatedTiles,
                                                 canLoadMore: canLoadMore)
                DispatchQueue.main.async {
                    completion(.success(outcome))
                }
            }
        }
    }

    /// 第 index 个开始，一批最多 maxConcurrentRequests 个；这一批全部回来（成功或失败）再跑下一批。
    private func execute(items: [RequestItem],
                         from index: Int,
                         collector: SearchCollector,
                         query: PlaceSearchQuery,
                         generation: Int,
                         completion: @escaping () -> Void) {
        // cancelAll() 之後（換地區／換關鍵字／離開頁面）就不要再把剩下的批次發出去。
        guard isCurrent(generation) else {
            completion()
            return
        }

        guard index < items.count else {
            completion()
            return
        }

        let end = min(index + maxConcurrentRequests, items.count)
        let group = DispatchGroup()

        for item in items[index..<end] {
            group.enter()
            register(item.search)
            item.search.start { [weak self] response, _ in
                collector.consume(response: response, item: item, query: query)
                self?.unregister(item.search)
                group.leave()
            }
        }

        group.notify(queue: batchQueue) { [weak self] in
            self?.execute(items: items,
                          from: end,
                          collector: collector,
                          query: query,
                          generation: generation,
                          completion: completion)
        }
    }

    static func makeGrid(center: CLLocationCoordinate2D,
                         radius: CLLocationDistance,
                         depth: Int) -> [PlaceSearchTile] {
        let region = MKCoordinateRegion(center: center,
                                        latitudinalMeters: radius * 2,
                                        longitudinalMeters: radius * 2)
        // 2×2 而不是 3×3：Apple 限流是 50 次/分钟，而一次搜索还要乘类别数。
        // 9 块 × 2 类 = 18 个请求，点三次就爆；4 块 × 2 类 = 8 个，宽裕很多。
        let latStep = region.span.latitudeDelta / 2.0
        let lonStep = region.span.longitudeDelta / 2.0

        var tiles: [PlaceSearchTile] = []
        for row in [0, 1] {
            for column in [0, 1] {
                let tileCenter = CLLocationCoordinate2D(
                    latitude: center.latitude + (Double(row) - 0.5) * latStep,
                    longitude: center.longitude + (Double(column) - 0.5) * lonStep
                )
                tiles.append(PlaceSearchTile(center: tileCenter,
                                             radius: radius * 0.5,
                                             depth: depth))
            }
        }
        return tiles
    }

    static func makeQuadrants(around tile: PlaceSearchTile) -> [PlaceSearchTile] {
        let region = MKCoordinateRegion(center: tile.center,
                                        latitudinalMeters: tile.radius * 2,
                                        longitudinalMeters: tile.radius * 2)
        let latOffset = region.span.latitudeDelta / 4.0
        let lonOffset = region.span.longitudeDelta / 4.0
        let subRadius = tile.radius * 0.72

        var tiles: [PlaceSearchTile] = []
        for latSign in [-1.0, 1.0] {
            for lonSign in [-1.0, 1.0] {
                let tileCenter = CLLocationCoordinate2D(
                    latitude: tile.center.latitude + latSign * latOffset,
                    longitude: tile.center.longitude + lonSign * lonOffset
                )
                tiles.append(PlaceSearchTile(center: tileCenter,
                                             radius: subRadius,
                                             depth: tile.depth + 1))
            }
        }
        return tiles
    }
}
