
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

enum MapSearchError: LocalizedError {
    case allRequestsFailed

    var errorDescription: String? {
        switch self {
        case .allRequestsFailed:
            return "搜索失败，请检查网络后重试。"
        }
    }
}

// MARK: - 搜索服务

final class PlaceSearchService {
    private static let maxDepth = 2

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
}

// MARK: - 请求执行

private extension PlaceSearchService {
    // 🌟 这里改好了：直接存 MKLocalSearch 对象
    struct RequestItem {
        let search: MKLocalSearch
        let kind: MapPlaceKind
        let tile: PlaceSearchTile
        /// keyword request 用：只收名称含「自修室 / study room」的结果。
        var requiresStudyRoomName = false
    }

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

            for text in ["自修室", "study room"] {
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

        var placesByID: [String: MapPlace] = [:]
        for place in existing {
            if let old = placesByID[place.id] {
                placesByID[place.id] = old.merged(with: place)
            } else {
                placesByID[place.id] = place
            }
        }

        var saturatedTiles = Set<PlaceSearchTile>()
        var failureCount = 0
        let lock = NSLock()
        let group = DispatchGroup()

        var runningSearches: [MKLocalSearch] = []

        for item in items {
            // 🌟 这里改好了：用 item.search
            let search = item.search
            runningSearches.append(search)
            group.enter()

            search.start { response, _ in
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
                    saturatedTiles.insert(item.tile)
                }
                if failed {
                    failureCount += 1
                }
                lock.unlock()

                group.leave()
            }
        }

        group.notify(queue: .main) {
            _ = runningSearches

            let allPlaces = Array(placesByID.values)
            if allPlaces.isEmpty && failureCount == items.count {
                completion(.failure(MapSearchError.allRequestsFailed))
                return
            }

            let canLoadMore = saturatedTiles.contains { $0.depth < PlaceSearchService.maxDepth }
            completion(.success(PlaceSearchOutcome(places: allPlaces,
                                                   saturatedTiles: Array(saturatedTiles),
                                                   canLoadMore: canLoadMore)))
        }
    }

    static func makeGrid(center: CLLocationCoordinate2D,
                         radius: CLLocationDistance,
                         depth: Int) -> [PlaceSearchTile] {
        let region = MKCoordinateRegion(center: center,
                                        latitudinalMeters: radius * 2,
                                        longitudinalMeters: radius * 2)
        let latStep = region.span.latitudeDelta / 3.0
        let lonStep = region.span.longitudeDelta / 3.0

        var tiles: [PlaceSearchTile] = []
        for row in -1...1 {
            for column in -1...1 {
                let tileCenter = CLLocationCoordinate2D(
                    latitude: center.latitude + Double(row) * latStep,
                    longitude: center.longitude + Double(column) * lonStep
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
