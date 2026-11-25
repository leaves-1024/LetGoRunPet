//
//  MapViewModel.swift
//  LetGoRunPet
//
//  把地图页的搜索状态集中起来：请求、加载更多、排序、推荐分数。
//  界面只负责显示，方便以后加测试。
//

import Foundation
import Combine
import CoreLocation

final class MapViewModel: ObservableObject {
    @Published private(set) var places: [MapPlace] = []
    @Published private(set) var isSearching = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasSearched = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var canLoadMore = false
    @Published private(set) var searchCenter: CLLocationCoordinate2D?

    /// 附近没搜到、最后靠「全港兜底」才出结果时为 true（界面上要提示用户）。
    @Published private(set) var usedWholeHongKongFallback = false

    /// 用户可以在顶部切换的筛选和范围。
    @Published var filter: MapPlaceFilter = .all
    @Published var keyword: String = ""
    @Published var radiusKm: Double = 3.0

    private let service = PlaceSearchService()
    private var searchToken = UUID()
    private var lastQuery: PlaceSearchQuery?
    private var saturatedTiles: [PlaceSearchTile] = []
    private var lastSearchRadius: CLLocationDistance = 3000

    var radiusMeters: CLLocationDistance {
        radiusKm * 1000
    }

    // MARK: - 搜索

    func search(center: CLLocationCoordinate2D) {
        let query = PlaceSearchQuery(center: center,
                                     radius: radiusMeters,
                                     filter: filter,
                                     keyword: keyword.trimmingCharacters(in: .whitespacesAndNewlines))

        let token = UUID()
        searchToken = token
        lastQuery = query
        lastSearchRadius = query.radius
        searchCenter = center
        saturatedTiles = []
        canLoadMore = false
        errorMessage = nil
        hasSearched = false
        isSearching = true
        isLoadingMore = false
        usedWholeHongKongFallback = false
        places = []

        // 上一次搜索还在路上的请求直接取消，别让它继续占配额、也避免旧结果晚到。
        service.cancelAll()

        service.search(query, partial: { [weak self] partialPlaces in
            guard let self = self, self.searchToken == token else { return }
            // 中心结果先出现，用户不用等到 9 个分块全部回来。
            self.places = partialPlaces
            self.hasSearched = true
        }, completion: { [weak self] result in
            guard let self = self, self.searchToken == token else { return }

            self.isSearching = false
            self.hasSearched = true

            switch result {
            case .success(let outcome):
                self.places = outcome.places
                self.saturatedTiles = outcome.saturatedTiles
                self.canLoadMore = outcome.canLoadMore
                self.errorMessage = nil

                if outcome.places.isEmpty {
                    self.runWholeHongKongFallback(for: query, token: token)
                }

            case .failure(let error):
                // 如果中心结果已经回来了，就保留它；只有完全没结果时才显示错误。
                if self.places.isEmpty {
                    self.errorMessage = error.localizedDescription
                    self.runWholeHongKongFallback(for: query, token: token)
                }
                self.canLoadMore = false
            }
        })
    }

    /// 关键字搜索在本地区域没结果时的兜底：用香港全域再搜一次，只发 1–2 个请求。
    private func runWholeHongKongFallback(for query: PlaceSearchQuery, token: UUID) {
        let keyword = query.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }

        service.searchWholeHongKong(keyword: keyword, filter: query.filter) { [weak self] places, allFailed in
            guard let self = self, self.searchToken == token else { return }

            guard !places.isEmpty else {
                if self.places.isEmpty {
                    self.errorMessage = allFailed
                        ? L10n.string("搜尋服務暫時不可用（網絡或 Apple 地圖），請稍後再試一次。")
                        : L10n.format("附近和全港都没有找到「%@」。换个说法，或把地图拖到目标区域再搜。", "\(keyword)")
                }
                return
            }

            self.places = places
            self.usedWholeHongKongFallback = true
            self.hasSearched = true
            self.isSearching = false
            self.canLoadMore = false
            self.errorMessage = nil
        }
    }

    /// 分块仍然触顶时，继续切成更小的块。
    func loadMore() {
        guard let query = lastQuery,
              !isSearching,
              !isLoadingMore,
              canLoadMore else { return }

        isLoadingMore = true
        let token = searchToken
        let existing = places
        let tiles = saturatedTiles

        service.loadMore(from: tiles,
                         query: query,
                         existing: existing) { [weak self] result in
            guard let self = self, self.searchToken == token else { return }
            self.isLoadingMore = false

            switch result {
            case .success(let outcome):
                self.places = outcome.places
                self.saturatedTiles = outcome.saturatedTiles
                self.canLoadMore = outcome.canLoadMore
            case .failure:
                self.canLoadMore = false
            }
        }
    }

    /// 离开地图页 / 切到别的 Tab 时调用：取消还没回来的请求，但保留已经显示的结果。
    func cancelInFlightRequests() {
        service.cancelAll()
        isSearching = false
        isLoadingMore = false
        canLoadMore = false
    }

    func clearResults() {
        // 换 token 让还在路上的旧请求失效，避免旧结果盖住新界面。
        searchToken = UUID()
        service.cancelAll()
        places = []
        isSearching = false
        isLoadingMore = false
        hasSearched = false
        errorMessage = nil
        canLoadMore = false
        saturatedTiles = []
        lastQuery = nil
        searchCenter = nil
        usedWholeHongKongFallback = false
    }

    // MARK: - 排序 / 推荐

    /// 规则排序：距离 60% + 收藏 28% + 当前类别 7% + 名称匹配 5%。
    /// 这是 Proposal 里「rule-based recommendation」的落点，不依赖服务器。
    func displayedPlaces(origin: CLLocationCoordinate2D?,
                         favouriteIDs: Set<String>) -> [MapPlace] {
        guard let center = origin ?? searchCenter else {
            return places
        }

        // 用「上一次真正送出搜索」的关键字，而不是输入框里正在编辑的文字，
        // 避免用户打字时列表顺序跳来跳去。
        let keywordText = lastQuery?.keyword ?? ""

        return places.sorted { lhs, rhs in
            let leftScore = recommendationScore(lhs,
                                                origin: center,
                                                favouriteIDs: favouriteIDs,
                                                keyword: keywordText)
            let rightScore = recommendationScore(rhs,
                                                 origin: center,
                                                 favouriteIDs: favouriteIDs,
                                                 keyword: keywordText)

            if abs(leftScore - rightScore) > 0.0001 {
                return leftScore > rightScore
            }

            let leftDistance = lhs.distance(from: center)
            let rightDistance = rhs.distance(from: center)
            if abs(leftDistance - rightDistance) > 1 {
                return leftDistance < rightDistance
            }

            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    func distance(to place: MapPlace,
                  from origin: CLLocationCoordinate2D?) -> CLLocationDistance? {
        guard let center = origin ?? searchCenter else { return nil }
        return place.distance(from: center)
    }

    private func recommendationScore(_ place: MapPlace,
                                     origin: CLLocationCoordinate2D,
                                     favouriteIDs: Set<String>,
                                     keyword: String) -> Double {
        let radius = max(lastSearchRadius, 100)
        let distance = place.distance(from: origin)
        let proximity = max(0, min(1, 1 - distance / radius))
        var score = proximity * 0.60

        if favouriteIDs.contains(place.id) {
            score += 0.28
        }

        if let query = lastQuery,
           let singleKind = query.filter.singleKind,
           place.kind == singleKind {
            score += 0.07
        }

        if !keyword.isEmpty && place.name.localizedCaseInsensitiveContains(keyword) {
            score += 0.05
        }

        return score
    }

    // MARK: - 推荐理由

    /// 详情页和列表上的短理由，让用户知道为什么排在这里。
    func recommendationReasons(for place: MapPlace,
                               origin: CLLocationCoordinate2D?,
                               favouriteIDs: Set<String>) -> [String] {
        var reasons: [String] = []

        if favouriteIDs.contains(place.id) {
            reasons.append(L10n.string("已收藏"))
        }

        if let distance = distance(to: place, from: origin) {
            reasons.append(L10n.format("距离 %@", "\(MapFormat.distance(distance))"))
        }

        switch place.kind {
        case .study:
            reasons.append(L10n.string("适合自习"))
        case .food:
            reasons.append(L10n.string("吃饭方便"))
        }

        if let query = lastQuery,
           let singleKind = query.filter.singleKind,
           place.kind == singleKind {
            reasons.append(L10n.string("符合当前筛选"))
        }

        return reasons
    }
}
