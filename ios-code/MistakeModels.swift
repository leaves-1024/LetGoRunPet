//
//  MistakeModels.swift
//  LetGoRunPet
//
//  Mistake Book（负责人：Pun Chung Hang）
//  本地版：JSON 存在 Application Support/LetGoRunPet，
//  图片存在 Application Support/LetGoRunPet/MistakeImages。
//  不依赖队友的 SwiftData 层，以后可以 map 去 Mistake / Tag / MistakeTag。
//

import Foundation
import Combine
import UIKit

extension Notification.Name {
    /// 错题本写盘后通知，用来让其他 MistakeStore 实例重新 load。
    static let mistakesDidChange = Notification.Name("letgorunpet.mistakesDidChange")
}

// MARK: - 错题记录

struct MistakeRecord: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var subject: String
    var note: String
    var tags: [String]
    var imageFileName: String?
    var createdAt: Date
    var reviewedAt: Date?
    /// 复习过几次；nil = 旧资料 / 从未复习。用 optional 让旧 JSON 可以继续 decode。
    var reviewCount: Int?

    init(id: UUID = UUID(),
         title: String,
         subject: String,
         note: String,
         tags: [String] = [],
         imageFileName: String? = nil,
         createdAt: Date = Date(),
         reviewedAt: Date? = nil,
         reviewCount: Int? = nil) {
        self.id = id
        self.title = title
        self.subject = subject
        self.note = note
        self.tags = tags
        self.imageFileName = imageFileName
        self.createdAt = createdAt
        self.reviewedAt = reviewedAt
        self.reviewCount = reviewCount
    }

    /// 简单的 spaced repetition：1 / 3 / 7 / 14 / 30 / 60 天。
    /// 第一次复习后 1 天再看，第二次 3 天，之后逐步拉长。
    private static let reviewIntervals = [1, 3, 7, 14, 30, 60]

    var nextReviewAt: Date? {
        guard let reviewedAt = reviewedAt else { return nil }
        let stage = max(0, (reviewCount ?? 0) - 1)
        let index = min(stage, Self.reviewIntervals.count - 1)
        let days = Self.reviewIntervals[index]
        return Calendar.current.date(byAdding: .day, value: days, to: reviewedAt)
    }

    /// 今天是否应该复习：从未复习，或已到下一次复习日期（按「日界」比较）。
    var isDue: Bool {
        guard let nextReviewAt = nextReviewAt else { return true }
        let calendar = Calendar.current
        return calendar.startOfDay(for: nextReviewAt) <= calendar.startOfDay(for: Date())
    }

    var isReviewed: Bool {
        !isDue
    }

    var needsReview: Bool {
        isDue
    }

    var displaySubject: String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return L10n.subject(trimmed.isEmpty ? "未分类" : trimmed)
    }

    /// 从未复习 = 放了几天；已复习但到期 = 逾期几天（日界差，不是 24 小时差）。
    var waitingDays: Int {
        let reference = nextReviewAt ?? createdAt
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day],
                                           from: calendar.startOfDay(for: reference),
                                           to: calendar.startOfDay(for: Date())).day ?? 0
        return max(0, days)
    }

    /// 还有几天到下一次复习（已排期时使用）。
    var daysUntilNextReview: Int? {
        guard let nextReviewAt = nextReviewAt else { return nil }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day],
                                           from: calendar.startOfDay(for: Date()),
                                           to: calendar.startOfDay(for: nextReviewAt)).day ?? 0
        return max(0, days)
    }

    var searchableText: String {
        ([title, subject, note] + tags)
            .joined(separator: " ")
            .lowercased()
    }
}

// MARK: - 筛选

enum MistakeStatusFilter: String, CaseIterable, Identifiable {
    case all
    case needsReview
    case reviewed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L10n.string("全部")
        case .needsReview: return L10n.string("待复习")
        case .reviewed: return L10n.string("已复习")
        }
    }

    var symbolName: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .needsReview: return "clock.fill"
        case .reviewed: return "checkmark.circle.fill"
        }
    }
}

// MARK: - 编辑器目标

enum MistakeEditorTarget: Identifiable {
    case new
    case edit(MistakeRecord)

    var id: String {
        switch self {
        case .new:
            return "new"
        case .edit(let record):
            return record.id.uuidString
        }
    }
}

// MARK: - 本地存储

final class MistakeStore: ObservableObject {
    @Published private(set) var mistakes: [MistakeRecord] = []
    @Published private(set) var lastError: String?

    private let fileManager = FileManager.default
    private let baseDirectory: URL
    private let imagesDirectory: URL
    private let fileURL: URL
    private let imageCache = NSCache<NSString, UIImage>()
    /// 讀檔失敗過就不要再寫：否則會用空/殘缺的陣列覆蓋掉可能還救得回來的檔案。
    private var loadFailed = false

    init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let base = appSupport.appendingPathComponent("LetGoRunPet", isDirectory: true)

        self.baseDirectory = base
        self.imagesDirectory = base.appendingPathComponent("MistakeImages", isDirectory: true)
        self.fileURL = base.appendingPathComponent("mistakes.json")

        imageCache.countLimit = 30
        createDirectories()
        load()
    }

    /// 另一個 MistakeStore 實例寫盤後，讓目前畫面重新讀取。
    func reload() {
        load()
    }

    // MARK: 查询

    var dueCount: Int {
        mistakes.filter { $0.needsReview }.count
    }

    var allSubjects: [String] {
        Array(Set(mistakes.map { $0.displaySubject }))
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var allTags: [String] {
        Array(Set(mistakes.flatMap { $0.tags }))
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func record(withID id: UUID) -> MistakeRecord? {
        mistakes.first(where: { $0.id == id })
    }

    func image(for record: MistakeRecord) -> UIImage? {
        guard let fileName = record.imageFileName else { return nil }

        if let cached = imageCache.object(forKey: fileName as NSString) {
            return cached
        }

        let url = imageURL(for: fileName)
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        imageCache.setObject(image, forKey: fileName as NSString)
        return image
    }

    // MARK: 写入

    /// 新增一条错题。
    /// - Returns: 新记录的 id；返回 nil 表示写盘失败（图片或 JSON），此时不会插入任何记录，
    ///   失败原因写在 `lastError`，调用方必须提示用户并留在编辑页，不能直接关闭。
    @discardableResult
    func add(title: String,
             subject: String,
             note: String,
             tags: [String],
             image: UIImage?) -> UUID? {
        var record = MistakeRecord(title: title,
                                   subject: subject,
                                   note: note,
                                   tags: cleanedTags(tags))

        if let image = image {
            guard let fileName = saveImage(image) else { return nil }
            record.imageFileName = fileName
        }

        mistakes.insert(record, at: 0)

        guard save() else {
            // 回滚：内存里也不留这条，避免「界面上有、重启后消失」。
            mistakes.removeAll(where: { $0.id == record.id })
            if let fileName = record.imageFileName {
                deleteImage(named: fileName)
            }
            return nil
        }
        return record.id
    }

    /// 更新一条错题。
    /// - Returns: true 表示已写入磁盘；false 表示写入失败（`lastError` 有原因），此时内存数据已回滚。
    @discardableResult
    func update(_ record: MistakeRecord,
                title: String,
                subject: String,
                note: String,
                tags: [String],
                image: UIImage?,
                removeImage: Bool) -> Bool {
        guard let index = mistakes.firstIndex(where: { $0.id == record.id }) else {
            lastError = L10n.string("这条错题已经不在列表里了，请返回后重试。")
            return false
        }

        var updated = mistakes[index]
        updated.title = title
        updated.subject = subject
        updated.note = note
        updated.tags = cleanedTags(tags)

        // 旧图先不删：等 JSON 真正写盘成功之后再删，避免写盘失败却把旧图弄丢。
        var oldFileNameToDelete: String?

        if let image = image {
            guard let newFileName = saveImage(image) else { return false }
            oldFileNameToDelete = updated.imageFileName
            updated.imageFileName = newFileName
        } else if removeImage {
            oldFileNameToDelete = updated.imageFileName
            updated.imageFileName = nil
        }

        let previous = mistakes[index]
        mistakes[index] = updated

        guard save() else {
            mistakes[index] = previous
            if let newFileName = updated.imageFileName,
               newFileName != previous.imageFileName {
                deleteImage(named: newFileName)
            }
            return false
        }

        if let oldFileName = oldFileNameToDelete,
           oldFileName != updated.imageFileName {
            deleteImage(named: oldFileName)
        }
        return true
    }

    /// 標記為已複習。
    /// 同一天重複標記只更新 `reviewedAt`、**不推進輪次**：輪次一推進，間隔會從 1 天跳到 3 天，
    /// 連按幾下就能把這題推到 60 天後（Today 那條路徑本來就有同日去重，這裡对齐）。
    @discardableResult
    func markReviewed(_ record: MistakeRecord) -> Bool {
        guard let index = mistakes.firstIndex(where: { $0.id == record.id }) else { return false }

        let previousReviewedAt = mistakes[index].reviewedAt
        let previousCount = mistakes[index].reviewCount

        let calendar = Calendar.current
        let alreadyToday = previousReviewedAt.map { calendar.isDateInToday($0) } ?? false

        mistakes[index].reviewedAt = Date()
        if !alreadyToday {
            mistakes[index].reviewCount = (previousCount ?? 0) + 1
        }

        guard save() else {
            mistakes[index].reviewedAt = previousReviewedAt
            mistakes[index].reviewCount = previousCount
            return false
        }
        return true
    }

    /// Today 的复习任务完成时调用。
    /// 同一天已在错题详情标记过就跳过，避免「取消勾选再勾选」重复推进轮次。
    /// 返回 (mistakeID, round)，让调用方接着发复习经验。
    static func completeReviewTask(mistakeID: String) -> (UUID, Int)? {
        guard let uuid = UUID(uuidString: mistakeID) else { return nil }
        let store = MistakeStore()
        guard let record = store.mistakes.first(where: { $0.id == uuid }) else { return nil }
        if let reviewedAt = record.reviewedAt,
           Calendar.current.isDateInToday(reviewedAt) {
            return nil
        }
        let round = (record.reviewCount ?? 0) + 1
        guard store.markReviewed(record) else { return nil }
        return (record.id, round)
    }

    /// 重新加入待复习：只清掉排期，**不回退轮次**。
    /// 轮次归零会让「复习 → 重新加入 → 复习」无限刷经验，所以轮次必须只增不减。
    @discardableResult
    func markNeedsReview(_ record: MistakeRecord) -> Bool {
        guard let index = mistakes.firstIndex(where: { $0.id == record.id }) else { return false }
        let previous = mistakes[index].reviewedAt
        mistakes[index].reviewedAt = nil
        guard save() else {
            mistakes[index].reviewedAt = previous
            return false
        }
        return true
    }

    /// 删除一筆错题。先把 record 从阵列移除并落盘，**写档成功后才删图**：
    /// 反过来做的话，写档失败会留下「记忆体已删、磁碟还在、图已消失」的幽灵错题。
    @discardableResult
    func delete(_ record: MistakeRecord) -> Bool {
        let previous = mistakes
        mistakes.removeAll(where: { $0.id == record.id })

        guard save() else {
            mistakes = previous
            return false
        }

        if let fileName = record.imageFileName {
            deleteImage(named: fileName)
        }
        return true
    }

    /// 清空整本错题本（「我的 → 删除我的数据」用）。
    /// 刻意不调 `save()`：这里要的是"文件消失"，写成空数组反而会在下次 load 时被当成一份有效数据。
    func deleteAll() {
        mistakes = []
        imageCache.removeAllObjects()
        try? fileManager.removeItem(at: fileURL)
        try? fileManager.removeItem(at: imagesDirectory)
        // 读档失败过（文件损坏）也要放开写入门槛，否则之后新增错题会一直失败
        loadFailed = false
        lastError = nil
        createDirectories()
        NotificationCenter.default.post(name: .mistakesDidChange, object: self)
    }

    // MARK: 私有

    private func cleanedTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tag in tags {
            let cleaned = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { continue }
            if seen.insert(cleaned).inserted {
                result.append(cleaned)
            }
        }
        return result
    }

    private func createDirectories() {
        do {
            try fileManager.createDirectory(at: imagesDirectory,
                                            withIntermediateDirectories: true)
        } catch {
            lastError = L10n.format("无法创建错题图片文件夹：%@", "\(error.localizedDescription)")
        }
    }

    private func imageURL(for fileName: String) -> URL {
        imagesDirectory.appendingPathComponent(fileName)
    }

    private func saveImage(_ image: UIImage) -> String? {
        let resized = image.resized(maxDimension: 1600)
        guard let data = resized.jpegData(compressionQuality: 0.82) else {
            lastError = L10n.string("图片压缩失败，请换一张图。")
            return nil
        }

        let fileName = UUID().uuidString + ".jpg"
        do {
            try data.write(to: imageURL(for: fileName), options: .atomic)
            return fileName
        } catch {
            lastError = L10n.format("图片保存失败：%@", "\(error.localizedDescription)")
            return nil
        }
    }

    private func deleteImage(named fileName: String) {
        imageCache.removeObject(forKey: fileName as NSString)
        try? fileManager.removeItem(at: imageURL(for: fileName))
    }

    private func load() {
        // 文件不存在 ＝ 没有数据（包括刚被「删除我的数据」清掉）。
        // 必须显式清空数组：别的 MistakeStore 实例收到 reload 时，
        // 如果这里直接 return，界面上会留着已经不存在的错题。
        guard fileManager.fileExists(atPath: fileURL.path) else {
            mistakes = []
            loadFailed = false
            return
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([MistakeRecord].self, from: data)
            mistakes = decoded.sorted { $0.createdAt > $1.createdAt }
            loadFailed = false
            lastError = nil
        } catch {
            // 讀失敗 ≠ 沒有資料。標記起來，之後任何寫入都會被擋住，
            // 免得一次解碼錯誤就把整份錯題本覆寫成空的。
            loadFailed = true
            lastError = L10n.format("读取错题本失败：%@", "\(error.localizedDescription)")
        }
    }

    @discardableResult
    private func save() -> Bool {
        guard !loadFailed else {
            lastError = L10n.string("錯題本讀取失敗，為避免覆蓋原有資料，這次不會儲存；請重開 App 或先備份 mistakes.json。")
            return false
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        do {
            let data = try encoder.encode(mistakes)
            try data.write(to: fileURL, options: .atomic)
            lastError = nil
            // 帶上 self，讓監聽端可以忽略「自己存檔」造成的 reload，
            // 否則會在 SwiftUI 的 view update 中改 @Published、出現 runtime 警告。
            NotificationCenter.default.post(name: .mistakesDidChange, object: self)
            return true
        } catch {
            lastError = L10n.format("保存错题本失败：%@", "\(error.localizedDescription)")
            return false
        }
    }
}

// MARK: - 图片缩放

extension UIImage {
    /// 存图前把最长边压到 1600px，避免错题照片把 App 撑大。
    func resized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }

        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

// MARK: - 複習任務的「今日」橋接
//
// 依 AGENTS.md 0.1：ContentView.swift 是 A 檔（只許追加、不改既有內容），
// 所以原本 `GoalStorage.openTask` / `removeOpenTask` 不分日期的問題不在 ContentView 裡改，
// 改成在 C 檔（錯題本）用 extension 追加「今日」版本，呼叫端也只改 C 檔。
//
// 修的 bug：
// 1. 排了 1/3/7/14 天複習後，詳情頁誤判「已加入今天」，按「從今天移除」會把整份計畫刪掉。
// 2. 同上原因，`addReviewTask` 永遠回 false，「再加入一次」按不動。
// 3. 連按「安排複習」會多排一組（日期往前移）。

extension GoalStorage {

    /// 只找「今天」的未完成複習任務（未來排程不算「已在今天」）。
    static func todayReviewTask(forMistakeID mistakeID: String) -> Goal? {
        load().first {
            $0.sourceMistakeID == mistakeID
            && !$0.isCompleted
            && Calendar.current.isDateInToday($0.startTime)
        }
    }

    /// 只移除「今天」那一筆；未來排定的複習任務一律保留。
    static func removeTodayReviewTask(forMistakeID mistakeID: String) {
        var all = load()
        let before = all.count
        all.removeAll {
            $0.sourceMistakeID == mistakeID
            && !$0.isCompleted
            && Calendar.current.isDateInToday($0.startTime)
        }
        guard all.count != before else { return }
        save(all)
        // `save` 本身不會發通知（要改它就是改 A 檔），所以在這裡補發。
        NotificationCenter.default.post(name: .goalsDidChange, object: nil)
    }

    /// 加入今天的複習任務。
    /// 原本的 `addReviewTask` 用不分日期的 `openTask` 判斷，排過計畫之後永遠回 false；
    /// 這裡自己建一筆，不動原本的函式。
    @discardableResult
    static func addTodayReviewTask(forMistakeID mistakeID: String,
                                   title: String,
                                   subject: String,
                                   minutes: Int,
                                   priority: Priority) -> Bool {
        guard todayReviewTask(forMistakeID: mistakeID) == nil else { return false }

        let now = Date()
        var all = load()
        all.append(Goal(title: title,
                        estimatedMinutes: minutes,
                        startTime: now,
                        endTime: now.addingTimeInterval(TimeInterval(minutes * 60)),
                        priority: priority,
                        sortIndex: (all.map { $0.sortIndex }.max() ?? 0) + 1,
                        subject: subject,
                        sourceMistakeID: mistakeID))
        save(all)
        NotificationCenter.default.post(name: .goalsDidChange, object: nil)
        return true
    }

    /// 已經有「未來、未完成」的複習任務就不要再排一組。
    @discardableResult
    static func scheduleReviewPlanOnce(forMistakeID mistakeID: String,
                                       title: String,
                                       subject: String,
                                       minutes: Int,
                                       priority: Priority) -> Int {
        let hasFuture = load().contains {
            $0.sourceMistakeID == mistakeID && !$0.isCompleted && $0.startTime > Date()
        }
        guard !hasFuture else { return 0 }
        return scheduleReviewPlan(forMistakeID: mistakeID,
                                  title: title,
                                  subject: subject,
                                  minutes: minutes,
                                  priority: priority)
    }
}
