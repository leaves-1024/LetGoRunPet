//
//  MistakeModels.swift
//  LetGoRunPet
//
//  Mistake Book・郁ｴ溯ｴ｣莠ｺ・啀un Chung Hang・・//  譛ｬ蝨ｰ迚茨ｼ哽SON 蟄伜惠 Application Support/LetGoRunPet・・//  蝗ｾ迚・ｭ伜惠 Application Support/LetGoRunPet/MistakeImages縲・//  荳堺ｾ晁ｵ夜弌蜿狗噪 SwiftData 螻ゑｼ御ｻ･蜷主庄莉･ map 蜴ｻ Mistake / Tag / MistakeTag縲・//

import Foundation
import Combine
import UIKit

// MARK: - 髞咎｢倩ｮｰ蠖・
struct MistakeRecord: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var subject: String
    var note: String
    var tags: [String]
    var imageFileName: String?
    var createdAt: Date
    var reviewedAt: Date?
    /// 螟堺ｹ霑・・谺｡・嬾il = 譌ｧ襍・侭 / 莉取悴螟堺ｹ縲ら畑 optional 隶ｩ譌ｧ JSON 蜿ｯ莉･扈ｧ扈ｭ decode縲・    var reviewCount: Int?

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

    /// 邂蜊慕噪 spaced repetition・・ / 3 / 7 / 14 / 30 / 60 螟ｩ縲・    /// 隨ｬ荳谺｡螟堺ｹ蜷・1 螟ｩ蜀咲恚・檎ｬｬ莠梧ｬ｡ 3 螟ｩ・御ｹ句錘騾先ｭ･諡蛾柄縲・    private static let reviewIntervals = [1, 3, 7, 14, 30, 60]

    var nextReviewAt: Date? {
        guard let reviewedAt = reviewedAt else { return nil }
        let stage = max(0, (reviewCount ?? 0) - 1)
        let index = min(stage, Self.reviewIntervals.count - 1)
        let days = Self.reviewIntervals[index]
        return Calendar.current.date(byAdding: .day, value: days, to: reviewedAt)
    }

    /// 莉雁､ｩ譏ｯ蜷ｦ蠎碑ｯ･螟堺ｹ・壻ｻ取悴螟堺ｹ・梧・蟾ｲ蛻ｰ荳倶ｸ谺｡螟堺ｹ譌･譛溘・    var isDue: Bool {
        guard let nextReviewAt = nextReviewAt else { return true }
        return nextReviewAt <= Date()
    }

    var isReviewed: Bool {
        !isDue
    }

    var needsReview: Bool {
        isDue
    }

    var displaySubject: String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "譛ｪ蛻・ｱｻ" : trimmed
    }

    /// 莉取悴螟堺ｹ = 謾ｾ莠・・螟ｩ・帛ｷｲ螟堺ｹ菴・芦譛・= 騾ｾ譛溷・螟ｩ縲・    var waitingDays: Int {
        let reference = nextReviewAt ?? createdAt
        let days = Calendar.current.dateComponents([.day], from: reference, to: Date()).day ?? 0
        return max(0, days)
    }

    /// 霑俶怏蜃螟ｩ蛻ｰ荳倶ｸ谺｡螟堺ｹ・亥ｷｲ謗呈悄譌ｶ菴ｿ逕ｨ・峨・    var daysUntilNextReview: Int? {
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

// MARK: - 遲幃・
enum MistakeStatusFilter: String, CaseIterable, Identifiable {
    case all
    case needsReview
    case reviewed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "蜈ｨ驛ｨ"
        case .needsReview: return "蠕・､堺ｹ"
        case .reviewed: return "蟾ｲ螟堺ｹ"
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

// MARK: - 郛冶ｾ大勣逶ｮ譬・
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

// MARK: - 譛ｬ蝨ｰ蟄伜お

final class MistakeStore: ObservableObject {
    @Published private(set) var mistakes: [MistakeRecord] = []
    @Published private(set) var lastError: String?

    private let fileManager = FileManager.default
    private let baseDirectory: URL
    private let imagesDirectory: URL
    private let fileURL: URL
    private let imageCache = NSCache<NSString, UIImage>()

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

    // MARK: 譟･隸｢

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

    // MARK: 蜀吝・

    /// 譁ｰ蠅樔ｸ譚｡髞咎｢倥・    /// - Returns: 譁ｰ隶ｰ蠖慕噪 id・幄ｿ泌屓 nil 陦ｨ遉ｺ蜀咏尨螟ｱ雍･・亥崟迚・・ JSON・会ｼ梧ｭ､譌ｶ荳堺ｼ壽薯蜈･莉ｻ菴戊ｮｰ蠖包ｼ・    ///   螟ｱ雍･蜴溷屏蜀吝惠 `lastError`・瑚ｰ・畑譁ｹ蠢・｡ｻ謠千､ｺ逕ｨ謌ｷ蟷ｶ逡吝惠郛冶ｾ鷹｡ｵ・御ｸ崎・逶ｴ謗･蜈ｳ髣ｭ縲・    @discardableResult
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
            // 蝗樊ｻ夲ｼ壼・蟄倬㈹荵滉ｸ咲蕗霑呎擅・碁∩蜈阪檎阜髱｢荳頑怏縲・㍾蜷ｯ蜷取ｶ亥､ｱ縲阪・            mistakes.removeAll(where: { $0.id == record.id })
            if let fileName = record.imageFileName {
                deleteImage(named: fileName)
            }
            return nil
        }
        return record.id
    }

    /// 譖ｴ譁ｰ荳譚｡髞咎｢倥・    /// - Returns: true 陦ｨ遉ｺ蟾ｲ蜀吝・逎∫尨・嫻alse 陦ｨ遉ｺ蜀吝・螟ｱ雍･・・lastError` 譛牙次蝗・会ｼ梧ｭ､譌ｶ蜀・ｭ俶焚謐ｮ蟾ｲ蝗樊ｻ壹・    @discardableResult
    func update(_ record: MistakeRecord,
                title: String,
                subject: String,
                note: String,
                tags: [String],
                image: UIImage?,
                removeImage: Bool) -> Bool {
        guard let index = mistakes.firstIndex(where: { $0.id == record.id }) else {
            lastError = "霑呎擅髞咎｢伜ｷｲ扈丈ｸ榊惠蛻苓｡ｨ驥御ｺ・ｼ瑚ｯｷ霑泌屓蜷朱㍾隸輔・
            return false
        }

        var updated = mistakes[index]
        updated.title = title
        updated.subject = subject
        updated.note = note
        updated.tags = cleanedTags(tags)

        // 譌ｧ蝗ｾ蜈井ｸ榊唖・夂ｭ・JSON 逵滓ｭ｣蜀咏尨謌仙粥荵句錘蜀榊唖・碁∩蜈榊・逶伜､ｱ雍･蜊ｴ謚頑立蝗ｾ蠑・ｸ｢縲・        var oldFileNameToDelete: String?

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

    func markReviewed(_ record: MistakeRecord) {
        guard let index = mistakes.firstIndex(where: { $0.id == record.id }) else { return }
        mistakes[index].reviewedAt = Date()
        mistakes[index].reviewCount = (mistakes[index].reviewCount ?? 0) + 1
        save()
    }

    /// Today 逧・､堺ｹ莉ｻ蜉｡螳梧・譌ｶ隹・畑縲・    /// 蜷御ｸ螟ｩ蟾ｲ蝨ｨ髞咎｢倩ｯｦ諠・・ｮｰ霑・ｰｱ霍ｳ霑・ｼ碁∩蜈阪悟叙豸亥鏡騾牙・蜍ｾ騾峨埼㍾螟肴耳霑幄ｽｮ谺｡縲・    /// 霑泌屓 (mistakeID, round)・瑚ｮｩ隹・畑譁ｹ謗･逹蜿大､堺ｹ扈城ｪ後・    static func completeReviewTask(mistakeID: String) -> (UUID, Int)? {
        guard let uuid = UUID(uuidString: mistakeID) else { return nil }
        let store = MistakeStore()
        guard let record = store.mistakes.first(where: { $0.id == uuid }) else { return nil }
        if let reviewedAt = record.reviewedAt,
           Calendar.current.isDateInToday(reviewedAt) {
            return nil
        }
        let round = (record.reviewCount ?? 0) + 1
        store.markReviewed(record)
        return (record.id, round)
    }

    /// 驥肴眠蜉蜈･蠕・､堺ｹ・壼宵貂・脂謗呈悄・・*荳榊屓騾霓ｮ谺｡**縲・    /// 霓ｮ谺｡蠖帝峺莨夊ｮｩ縲悟､堺ｹ 竊・驥肴眠蜉蜈･ 竊・螟堺ｹ縲肴裏髯仙姐扈城ｪ鯉ｼ梧園莉･霓ｮ谺｡蠢・｡ｻ蜿ｪ蠅樔ｸ榊㍼縲・    func markNeedsReview(_ record: MistakeRecord) {
        guard let index = mistakes.firstIndex(where: { $0.id == record.id }) else { return }
        mistakes[index].reviewedAt = nil
        save()
    }

    func delete(_ record: MistakeRecord) {
        if let fileName = record.imageFileName {
            deleteImage(named: fileName)
        }
        mistakes.removeAll(where: { $0.id == record.id })
        save()
    }

    // MARK: 遘∵怏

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
            lastError = "譌豕募・蟒ｺ髞咎｢伜崟迚・枚莉ｶ螟ｹ・喀(error.localizedDescription)"
        }
    }

    private func imageURL(for fileName: String) -> URL {
        imagesDirectory.appendingPathComponent(fileName)
    }

    private func saveImage(_ image: UIImage) -> String? {
        let resized = image.resized(maxDimension: 1600)
        guard let data = resized.jpegData(compressionQuality: 0.82) else {
            lastError = "蝗ｾ迚・視郛ｩ螟ｱ雍･・瑚ｯｷ謐｢荳蠑蝗ｾ縲・
            return nil
        }

        let fileName = UUID().uuidString + ".jpg"
        do {
            try data.write(to: imageURL(for: fileName), options: .atomic)
            return fileName
        } catch {
            lastError = "蝗ｾ迚・ｿ晏ｭ伜､ｱ雍･・喀(error.localizedDescription)"
            return nil
        }
    }

    private func deleteImage(named fileName: String) {
        imageCache.removeObject(forKey: fileName as NSString)
        try? fileManager.removeItem(at: imageURL(for: fileName))
    }

    private func load() {
        guard fileManager.fileExists(atPath: fileURL.path) else { return }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([MistakeRecord].self, from: data)
            mistakes = decoded.sorted { $0.createdAt > $1.createdAt }
        } catch {
            lastError = "隸ｻ蜿夜漠鬚俶悽螟ｱ雍･・喀(error.localizedDescription)"
        }
    }

    @discardableResult
    private func save() -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        do {
            let data = try encoder.encode(mistakes)
            try data.write(to: fileURL, options: .atomic)
            lastError = nil
            return true
        } catch {
            lastError = "菫晏ｭ倬漠鬚俶悽螟ｱ雍･・喀(error.localizedDescription)"
            return false
        }
    }
}

// MARK: - 蝗ｾ迚・ｼｩ謾ｾ

extension UIImage {
    /// 蟄伜崟蜑肴滑譛髟ｿ霎ｹ蜴句芦 1600px・碁∩蜈埼漠鬚倡・迚・滑 App 謦大､ｧ縲・    func resized(maxDimension: CGFloat) -> UIImage {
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
