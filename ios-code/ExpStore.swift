//
//  ExpStore.swift
//  LetGoRunPet
//
//  数据层唯一入口：事件表 + 经验账本 + 派生数字 + 原子落盘。
//  对应 docs/升级方案.md §2（数据模型）、§3（经验规则）、§5（幂等）、§6（持久化）。
//
//  设计要点：
//  - 只增不改：会话、目标完成、复习都是一条条事件，不改不删；
//  - 单一真相：等级与经验**不存储**，一律由账本现场派生，杜绝两边打架；
//  - 幂等：任何发奖先查账本唯一键，重复触发静默跳过；
//  - 今日额度（今日有效专注 − 今日已核销）也是派生的，没有单独的计数器会漂移。
//

import Foundation
import Combine

final class ExpStore: ObservableObject {

    static let shared = ExpStore()

    /// 任何写入都会让这个值变化，AppStore / View 据此刷新
    @Published private(set) var database: ExpDatabase = .empty

    /// 账本键索引，避免每次线性查找
    private var ledgerKeys: Set<String> = []

    private let ioQueue = DispatchQueue(label: "letgorunpet.expstore.io", qos: .utility)
    private let calendar = Calendar.current

    private static let schemaVersion = ExpDatabase.currentSchemaVersion

    // MARK: - 路径

    private var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        return base.appendingPathComponent("LetGoRunPet", isDirectory: true)
    }

    private var fileURL: URL { directoryURL.appendingPathComponent("exp-database.json") }
    private var backupURL: URL { directoryURL.appendingPathComponent("exp-database.bak.json") }

    // MARK: - 生命周期

    private init() {
        load()
        migrateLegacyKeys()
    }

    private func load() {
        if let loaded = decode(from: fileURL) {
            install(loaded)
            return
        }
        // 主文件坏了就退回备份
        if let backup = decode(from: backupURL) {
            install(backup)
            // 恢复备份时不要再把坏掉的主文件覆盖到 backup 上
            persist(replacingPrimary: true)
            return
        }
        install(.empty)
    }

    private func decode(from url: URL) -> ExpDatabase? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ExpDatabase.self, from: data)
    }

    private func install(_ db: ExpDatabase) {
        database = db
        ledgerKeys = Set(db.ledger.map(\.key))
    }

    /// 旧版键一次性清掉（方案 §6：旧专注数据丢弃，不做历史导入）
    private func migrateLegacyKeys() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "todayFocusSeconds")
        defaults.removeObject(forKey: "lastFocusDate")
    }

    /// 清空全部学习数据（事件表 + 账本）。错题本与目标不在这里，互不影响。
    func resetAll() {
        install(.empty)
        // 不能走預設的 persist()：它會把「清除前的主檔」複製成 .bak，
        // 之後主檔一壞掉 load() 就會把整份舊資料還原回來（跟「無法恢復」矛盾）。
        persist(replacingPrimary: true)

        let backup = backupURL
        ioQueue.async {
            try? FileManager.default.removeItem(at: backup)
        }
    }

    // MARK: - 备份导入

    enum ImportFailure: LocalizedError {
        case unreadable
        case unsupportedVersion(Int)
        case corrupted

        var errorDescription: String? {
            switch self {
            case .unreadable:
                return L10n.string("读不到这个文件，换一个再试。")
            case .unsupportedVersion(let version):
                return L10n.format("这份备份来自更新的版本（v%@），当前 App 打不开。", "\(version)")
            case .corrupted:
                return L10n.string("这个文件不是 LetGoRunPet 的备份。")
            }
        }
    }

    /// 从导出的 JSON 备份恢复。解析成功才覆盖；覆盖前旧数据会先存成 .bak。
    /// 返回恢复后账本里的记录条数。
    @discardableResult
    func importDatabase(from url: URL) throws -> Int {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else {
            throw ImportFailure.unreadable
        }

        // 导出用 ISO8601 日期，内部落盘用默认时间戳，两种都认
        var decoded = try? JSONDecoder().decode(ExpDatabase.self, from: data)
        if decoded == nil {
            let iso = JSONDecoder()
            iso.dateDecodingStrategy = .iso8601
            decoded = try? iso.decode(ExpDatabase.self, from: data)
        }
        guard let imported = decoded else {
            throw ImportFailure.corrupted
        }
        guard imported.schemaVersion <= Self.schemaVersion else {
            throw ImportFailure.unsupportedVersion(imported.schemaVersion)
        }

        install(imported)
        // 走正常落盘：当前主文件会先复制成 .bak，导错了还能退回
        persist()
        return imported.ledger.count
    }

    // MARK: - 落盘

    private func persist(replacingPrimary: Bool = false) {
        let snapshot = database
        let file = fileURL
        let backup = backupURL
        let dir = directoryURL

        ioQueue.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

            guard let data = try? JSONEncoder().encode(snapshot) else { return }

            // 正常写入先备份旧文件；恢复备份时跳过
            if !replacingPrimary, fm.fileExists(atPath: file.path) {
                try? fm.removeItem(at: backup)
                try? fm.copyItem(at: file, to: backup)
            }
            try? data.write(to: file, options: .atomic)
        }
    }

    // MARK: - 账本与经验（§2.2 / §5.1）

    var totalExp: Int {
        database.ledger.reduce(0) { $0 + $1.amount }
    }

    /// 由总经验派生的等级与当前级内经验（§4.3 逐级结算）
    var levelInfo: (level: Int, exp: Int, needed: Int) {
        var level = 1
        var remaining = totalExp
        while remaining >= ExpRules.levelExpNeeded(level) {
            remaining -= ExpRules.levelExpNeeded(level)
            level += 1
        }
        return (level, remaining, ExpRules.levelExpNeeded(level))
    }

    func hasAward(_ key: String) -> Bool {
        ledgerKeys.contains(key)
    }

    /// 发奖：键已存在则静默跳过，返回是否真的发放了
    @discardableResult
    private func award(key: String, source: ExpSource, amount: Int, at: Date) -> Bool {
        guard amount > 0, !hasAward(key) else { return false }
        let record = ExpAwardRecord(key: key, source: source, amount: amount, at: at)
        database.ledger.append(record)
        ledgerKeys.insert(key)
        persist()
        return true
    }

    // MARK: - 今日额度（§1 口径）

    private func isToday(_ date: Date) -> Bool {
        calendar.isDateInToday(date)
    }

    /// 今日真实专注分钟（统计页 / 热力图用，含前 5 分钟热身）
    var todayRealMinutes: Int {
        database.sessions
            .filter { $0.kind == .focus && isToday($0.startedAt) }
            .reduce(0) { $0 + $1.realMinutes }
    }

    /// 今日有效额度 E = min(300, Σ max(0, 会话分钟 − 5))
    var todayEffectiveMinutes: Int {
        let sum = database.sessions
            .filter { $0.kind == .focus && isToday($0.startedAt) }
            .reduce(0) { $0 + ExpRules.sessionEffectiveMinutes(realMinutes: $1.realMinutes) }
        return min(ExpRules.dailyFocusCapMinutes, sum)
    }

    /// 今日已核销的额度（由目标完成事件派生，没有独立计数器）
    var todayConsumedMinutes: Int {
        database.goalEvents
            .filter { isToday($0.at) }
            .reduce(0) { $0 + $1.consumedMinutes }
    }

    /// 可用额度 A = E − 已核销
    var availableMinutes: Int {
        max(0, todayEffectiveMinutes - todayConsumedMinutes)
    }

    // MARK: - 专注结算（§3.1）

    /// 结算一次专注。时长用起止时间计算（不依赖 Timer 自减），休息不产生经验与额度。
    @discardableResult
    func settleFocusSession(startedAt: Date,
                            endedAt: Date,
                            kind: SessionKind = .focus,
                            endReason: EndReason = .completed,
                            goalID: UUID? = nil) -> Int {
        let seconds = max(0, endedAt.timeIntervalSince(startedAt))
        let realMinutes = Int(floor(seconds / 60))

        var awarded = 0
        if kind == .focus {
            let sessionEff = ExpRules.sessionEffectiveMinutes(realMinutes: realMinutes)
            // 今日额度按「已发的有效分钟」算，不受活力倍率影响
            let base = ExpRules.focusExp(sessionEffective: sessionEff,
                                         todayAwarded: todayEffectiveMinutes)
            // 先按结算时的活力定倍率
            awarded = EnergyRules.exp(base: base, value: EnergyStore.shared.settledValue(at: endedAt))
        }

        let levelBefore = levelInfo.level

        let session = FocusSessionRecord(startedAt: startedAt,
                                         endedAt: endedAt,
                                         realMinutes: realMinutes,
                                         kind: kind,
                                         endReason: endReason,
                                         goalID: goalID,
                                         expAwarded: awarded,
                                         ruleVersion: ExpRules.ruleVersion)
        database.sessions.append(session)

        if awarded > 0 {
            award(key: ExpRules.focusKey(sessionID: session.id),
                  source: .focus,
                  amount: awarded,
                  at: endedAt)
        } else {
            persist()
        }

        // 经验算完再加活力；升级则直接回满（顺序不能反，否则倍率会用到这次刚加的点数）
        // 切 Tab / 离开页面会记成 .killed，那仍然是一段真实专注；只有按「跳过」才算放弃
        if kind == .focus {
            let countsForEnergy = (endReason != .skipped)
            if countsForEnergy {
                EnergyStore.shared.applyFocusGain(realMinutes: realMinutes, at: endedAt)
            }
            if levelInfo.level > levelBefore {
                EnergyStore.shared.refillToMax(at: endedAt)
            }
        }

        return awarded
    }

    // MARK: - 目标核销（§3.2）

    /// 勾选完成目标。额度够就 1:1 发等额经验；不够也照常完成，只是不发经验。
    /// 同一目标同一天最多成功核销一次；上一次因额度不足拿 0 的，允许当天重试。
    @discardableResult
    func redeemGoal(goalID: UUID, estimatedMinutes: Int, at date: Date = Date()) -> RedeemResult {
        if database.goalEvents.contains(where: {
            $0.goalID == goalID && isToday($0.at) && $0.expAwarded > 0
        }) {
            return .alreadyRedeemed
        }

        let redeem = ExpRules.goalRedeem(available: availableMinutes,
                                         estimatedMinutes: estimatedMinutes)
        guard redeem.exp > 0 else {
            database.goalEvents.append(GoalDoneRecord(goalID: goalID,
                                                      at: date,
                                                      estimatedMinutes: estimatedMinutes,
                                                      expAwarded: 0,
                                                      consumedMinutes: 0))
            persist()
            return .notEnoughQuota
        }

        database.goalEvents.append(GoalDoneRecord(goalID: goalID,
                                                  at: date,
                                                  estimatedMinutes: estimatedMinutes,
                                                  expAwarded: redeem.exp,
                                                  consumedMinutes: redeem.consumed))
        award(key: ExpRules.goalKey(goalID: goalID, date: date),
              source: .goal,
              amount: redeem.exp,
              at: date)

        return .awarded(redeem.exp)
    }

    // MARK: - 复习（§3.3）

    private var todayReviewAwardCount: Int {
        database.ledger.filter { $0.source == .review && isToday($0.at) }.count
    }

    /// 复习一次错题。轮次幂等 + 每题每天最多一次 + 单日次数上限。
    @discardableResult
    func review(mistakeID: UUID, round: Int, at date: Date = Date()) -> Int {
        let key = ExpRules.reviewKey(mistakeID: mistakeID, round: round)
        let alreadyToday = database.ledger.contains {
            $0.source == .review
            && $0.key.hasPrefix("review:\(mistakeID.uuidString):")
            && isToday($0.at)
        }

        var awarded = 0
        if !hasAward(key), !alreadyToday, todayReviewAwardCount < ExpRules.reviewDailyCap {
            awarded = ExpRules.reviewExp(round: round)
        }

        database.reviewEvents.append(ReviewRecord(mistakeID: mistakeID,
                                                  round: round,
                                                  at: date,
                                                  expAwarded: awarded))

        if awarded > 0 {
            award(key: key, source: .review, amount: awarded, at: date)
        } else {
            persist()
        }
        return awarded
    }

    // MARK: - 任务（保留旧 TaskItem 体系时使用）

    static let taskReward = 10

    @discardableResult
    func completeTask(taskID: String, at date: Date = Date()) -> Int {
        let key = "task:\(taskID)"
        let awarded = hasAward(key) ? 0 : Self.taskReward
        if awarded > 0 {
            award(key: key, source: .task, amount: awarded, at: date)
        }
        return awarded
    }

    // MARK: - 供统计页使用的派生

    func focusMinutes(on day: Date) -> Int {
        database.sessions
            .filter { $0.kind == .focus && calendar.isDate($0.startedAt, inSameDayAs: day) }
            .reduce(0) { $0 + $1.realMinutes }
    }

    func sessions(on day: Date) -> [FocusSessionRecord] {
        database.sessions
            .filter { $0.kind == .focus && calendar.isDate($0.startedAt, inSameDayAs: day) }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// 某天完成的目标数（同一目标同一天只算一次，避免勾选/取消造成重复计数）
    func completedGoalCount(on day: Date) -> Int {
        let ids = database.goalEvents
            .filter { calendar.isDate($0.at, inSameDayAs: day) }
            .map(\.goalID)
        return Set(ids).count
    }

    /// 某天获得的经验（账本按天汇总）
    func expEarned(on day: Date) -> Int {
        database.ledger
            .filter { calendar.isDate($0.at, inSameDayAs: day) }
            .reduce(0) { $0 + $1.amount }
    }
}
