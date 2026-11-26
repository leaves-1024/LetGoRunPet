//
//  MapSearchCache.swift
//  LetGoRunPet
//
//  地图搜索结果落盘：同一组「中心 / 半径 / 筛选 / 关键字」10 分钟内再搜直接读缓存，
//  不再打 Apple 地图（那 50 次/分钟的限流就是这么撞的），离线也能看到上次的结果。
//
//  存在 Caches 目录：不占备份、卸载即清，符合「搜索结果是可再生的临时数据」这个定位。
//

import Foundation

final class MapSearchCache {
    static let shared = MapSearchCache()

    private struct Entry: Codable {
        let savedAt: Date
        let places: [MapPlace]
    }

    /// 缓存有效期：10 分钟。太短起不到省配额的作用，太长会让用户看到过时的店。
    private static let maxAge: TimeInterval = 10 * 60
    /// 最多留 40 组，超出按时间淘汰（一次搜索最多几十个地点，体积可控）。
    private static let maxEntries = 40

    private var entries: [String: Entry] = [:]
    private let lock = NSLock()
    private let fileURL: URL

    private init() {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = directory.appendingPathComponent("map-search-cache.json")
        load()
    }

    func places(for key: String) -> [MapPlace]? {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[key],
              Date().timeIntervalSince(entry.savedAt) < Self.maxAge,
              !entry.places.isEmpty else { return nil }
        return entry.places
    }

    func store(_ places: [MapPlace], for key: String) {
        guard !places.isEmpty else { return }
        lock.lock()
        entries[key] = Entry(savedAt: Date(), places: places)
        if entries.count > Self.maxEntries {
            let keep = entries
                .sorted { $0.value.savedAt > $1.value.savedAt }
                .prefix(Self.maxEntries)
            entries = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        let snapshot = entries
        lock.unlock()
        persist(snapshot)
    }

    // MARK: - 落盘

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else { return }
        entries = decoded.filter { Date().timeIntervalSince($0.value.savedAt) < Self.maxAge }
    }

    private func persist(_ snapshot: [String: Entry]) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
