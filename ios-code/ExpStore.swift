//
//  ExpStore.swift
//  LetGoRunPet
//
//  謨ｰ謐ｮ螻ょ髪荳蜈･蜿｣・壻ｺ倶ｻｶ陦ｨ + 扈城ｪ瑚ｴｦ譛ｬ + 豢ｾ逕滓焚蟄・+ 蜴溷ｭ占誠逶倥・//  蟇ｹ蠎・docs/蜊・ｺｧ譁ｹ譯・md ﾂｧ2・域焚謐ｮ讓｡蝙具ｼ峨・ｧ3・育ｻ城ｪ瑚ｧ・・・峨・ｧ5・亥ｹらｭ会ｼ峨・ｧ6・域戟荵・喧・峨・//
//  隶ｾ隶｡隕∫せ・・//  - 蜿ｪ蠅樔ｸ肴隼・壻ｼ夊ｯ昴∫岼譬・ｮ梧・縲∝､堺ｹ驛ｽ譏ｯ荳譚｡譚｡莠倶ｻｶ・御ｸ肴隼荳榊唖・・//  - 蜊穂ｸ逵溽嶌・夂ｭ臥ｺｧ荳守ｻ城ｪ・*荳榊ｭ伜お**・御ｸ蠕狗罰雍ｦ譛ｬ邇ｰ蝨ｺ豢ｾ逕滂ｼ梧撩扈昜ｸ､霎ｹ謇捺楔・・//  - 蟷らｭ会ｼ壻ｻｻ菴募書螂門・譟･雍ｦ譛ｬ蜚ｯ荳髞ｮ・碁㍾螟崎ｧｦ蜿鷹撕鮟倩ｷｳ霑・ｼ・//  - 莉頑律鬚晏ｺｦ・井ｻ頑律譛画譜荳捺ｳｨ 竏・莉頑律蟾ｲ譬ｸ髞・我ｹ滓弍豢ｾ逕溽噪・梧ｲ｡譛牙黒迢ｬ逧・ｮ｡謨ｰ蝎ｨ莨壽ｼらｧｻ縲・//

import Foundation
import Combine

final class ExpStore: ObservableObject {

    static let shared = ExpStore()

    /// 莉ｻ菴募・蜈･驛ｽ莨夊ｮｩ霑吩ｸｪ蛟ｼ蜿伜喧・窟ppStore / View 謐ｮ豁､蛻ｷ譁ｰ
    @Published private(set) var database: ExpDatabase = .empty

    /// 雍ｦ譛ｬ髞ｮ邏｢蠑包ｼ碁∩蜈肴ｯ乗ｬ｡郤ｿ諤ｧ譟･謇ｾ
    private var ledgerKeys: Set<String> = []

    private let ioQueue = DispatchQueue(label: "letgorunpet.expstore.io", qos: .utility)
    private let calendar = Calendar.current

    private static let schemaVersion = ExpDatabase.currentSchemaVersion

    // MARK: - 霍ｯ蠕・
    private var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        return base.appendingPathComponent("LetGoRunPet", isDirectory: true)
    }

    private var fileURL: URL { directoryURL.appendingPathComponent("exp-database.json") }
    private var backupURL: URL { directoryURL.appendingPathComponent("exp-database.bak.json") }

    // MARK: - 逕溷多蜻ｨ譛・
    private init() {
        load()
        migrateLegacyKeys()
    }

    private func load() {
        if let loaded = decode(from: fileURL) {
            install(loaded)
            return
        }
        // 荳ｻ譁・ｻｶ蝮丈ｺ・ｰｱ騾蝗槫､・ｻｽ
        if let backup = decode(from: backupURL) {
            install(backup)
            // 荳崎ｦ∝・謚雁搶謗臥噪荳ｻ譁・ｻｶ隕・尠蛻ｰ莉咲┯蜿ｯ逕ｨ逧・backup 荳・            persist(replacingPrimary: true)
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

    /// 譌ｧ迚磯醗荳谺｡諤ｧ貂・脂・域婿譯・ﾂｧ6・壽立荳捺ｳｨ謨ｰ謐ｮ荳｢蠑・ｼ御ｸ榊★蜴・彰蟇ｼ蜈･・・    private func migrateLegacyKeys() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "todayFocusSeconds")
        defaults.removeObject(forKey: "lastFocusDate")
    }

    /// 貂・ｩｺ蜈ｨ驛ｨ蟄ｦ荵謨ｰ謐ｮ・井ｺ倶ｻｶ陦ｨ + 雍ｦ譛ｬ・峨る漠鬚俶悽荳守岼譬・ｸ榊惠霑咎㈹・御ｺ剃ｸ榊ｽｱ蜩阪・    func resetAll() {
        install(.empty)
        persist()
    }

    // MARK: - 關ｽ逶・
    private func persist(replacingPrimary: Bool = false) {
        let snapshot = database
        let file = fileURL
        let backup = backupURL
        let dir = directoryURL

        ioQueue.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

            guard let data = try? JSONEncoder().encode(snapshot) else { return }

            // 豁｣蟶ｸ蜀吝・蜈亥､・ｻｽ譌ｧ譁・ｻｶ・帶△螟榊､・ｻｽ譌ｶ荳崎・謚雁搶荳ｻ譁・ｻｶ逶門芦 backup縲・            if !replacingPrimary, fm.fileExists(atPath: file.path) {
                try? fm.removeItem(at: backup)
                try? fm.copyItem(at: file, to: backup)
            }
            try? data.write(to: file, options: .atomic)
        }
    }

    // MARK: - 雍ｦ譛ｬ荳守ｻ城ｪ鯉ｼ按ｧ2.2 / ﾂｧ5.1・・
    var totalExp: Int {
        database.ledger.reduce(0) { $0 + $1.amount }
    }

    /// 逕ｱ諤ｻ扈城ｪ梧ｴｾ逕溽噪遲臥ｺｧ荳主ｽ灘燕郤ｧ蜀・ｻ城ｪ鯉ｼ按ｧ4.3 騾千ｺｧ扈鍋ｮ暦ｼ・    var levelInfo: (level: Int, exp: Int, needed: Int) {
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

    /// 蜿大･厄ｼ夐醗蟾ｲ蟄伜惠蛻咎撕鮟倩ｷｳ霑・ｼ瑚ｿ泌屓譏ｯ蜷ｦ逵溽噪蜿第叛莠・    @discardableResult
    private func award(key: String, source: ExpSource, amount: Int, at: Date) -> Bool {
        guard amount > 0, !hasAward(key) else { return false }
        let record = ExpAwardRecord(key: key, source: source, amount: amount, at: at)
        database.ledger.append(record)
        ledgerKeys.insert(key)
        persist()
        return true
    }

    // MARK: - 莉頑律鬚晏ｺｦ・按ｧ1 蜿｣蠕・ｼ・
    private func isToday(_ date: Date) -> Bool {
        calendar.isDateInToday(date)
    }

    /// 莉頑律逵溷ｮ樔ｸ捺ｳｨ蛻・帖・育ｻ溯ｮ｡鬘ｵ / 辜ｭ蜉帛崟逕ｨ・悟性蜑・5 蛻・帖辜ｭ霄ｫ・・    var todayRealMinutes: Int {
        database.sessions
            .filter { $0.kind == .focus && isToday($0.startedAt) }
            .reduce(0) { $0 + $1.realMinutes }
    }

    /// 莉頑律譛画譜鬚晏ｺｦ E = min(300, ﾎ｣ max(0, 莨夊ｯ晏・髓・竏・5))
    var todayEffectiveMinutes: Int {
        let sum = database.sessions
            .filter { $0.kind == .focus && isToday($0.startedAt) }
            .reduce(0) { $0 + ExpRules.sessionEffectiveMinutes(realMinutes: $1.realMinutes) }
        return min(ExpRules.dailyFocusCapMinutes, sum)
    }

    /// 莉頑律蟾ｲ譬ｸ髞逧・｢晏ｺｦ・育罰逶ｮ譬・ｮ梧・莠倶ｻｶ豢ｾ逕滂ｼ梧ｲ｡譛臥峡遶玖ｮ｡謨ｰ蝎ｨ・・    var todayConsumedMinutes: Int {
        database.goalEvents
            .filter { isToday($0.at) }
            .reduce(0) { $0 + $1.consumedMinutes }
    }

    /// 蜿ｯ逕ｨ鬚晏ｺｦ A = E 竏・蟾ｲ譬ｸ髞
    var availableMinutes: Int {
        max(0, todayEffectiveMinutes - todayConsumedMinutes)
    }

    // MARK: - 荳捺ｳｨ扈鍋ｮ暦ｼ按ｧ3.1・・
    private var todayFocusExpAwarded: Int {
        database.sessions
            .filter { $0.kind == .focus && isToday($0.startedAt) }
            .reduce(0) { $0 + $1.expAwarded }
    }

    /// 扈鍋ｮ嶺ｸ谺｡荳捺ｳｨ縲よ慮髟ｿ逕ｨ襍ｷ豁｢譌ｶ髣ｴ隶｡邂暦ｼ井ｸ堺ｾ晁ｵ・Timer 閾ｪ蜃擾ｼ会ｼ御ｼ第・荳堺ｺｧ逕溽ｻ城ｪ御ｸ朱｢晏ｺｦ縲・    @discardableResult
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
            awarded = ExpRules.focusExp(sessionEffective: sessionEff,
                                        todayAwarded: todayFocusExpAwarded)
        }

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

        return awarded
    }

    // MARK: - 逶ｮ譬・ｸ髞・按ｧ3.2・・
    /// 蜍ｾ騾牙ｮ梧・逶ｮ譬・る｢晏ｺｦ螟溷ｰｱ 1:1 蜿醍ｭ蛾｢晉ｻ城ｪ鯉ｼ帑ｸ榊､滉ｹ溽・蟶ｸ螳梧・・悟宵譏ｯ荳榊書扈城ｪ後・    /// 蜷御ｸ逶ｮ譬・酔荳螟ｩ譛螟壽・蜉滓ｸ髞荳谺｡・帑ｸ贋ｸ谺｡蝗鬚晏ｺｦ荳崎ｶｳ諡ｿ 0 逧・ｼ悟・隶ｸ蠖灘､ｩ驥崎ｯ輔・    @discardableResult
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

    // MARK: - 螟堺ｹ・按ｧ3.3・・
    private var todayReviewAwardCount: Int {
        database.ledger.filter { $0.source == .review && isToday($0.at) }.count
    }

    /// 螟堺ｹ荳谺｡髞咎｢倥りｽｮ谺｡蟷らｭ・+ 豈城｢俶ｯ丞､ｩ譛螟壻ｸ谺｡ + 蜊墓律谺｡謨ｰ荳企剞縲・    @discardableResult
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

    // MARK: - 莉ｻ蜉｡・井ｿ晉蕗譌ｧ TaskItem 菴鍋ｳｻ譌ｶ菴ｿ逕ｨ・・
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

    // MARK: - 萓帷ｻ溯ｮ｡鬘ｵ菴ｿ逕ｨ逧・ｴｾ逕・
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

    /// 譟仙､ｩ螳梧・逧・岼譬・焚・亥酔荳逶ｮ譬・酔荳螟ｩ蜿ｪ邂嶺ｸ谺｡・碁∩蜈榊鏡騾・蜿匁ｶ磯謌宣㍾螟崎ｮ｡謨ｰ・・    func completedGoalCount(on day: Date) -> Int {
        let ids = database.goalEvents
            .filter { calendar.isDate($0.at, inSameDayAs: day) }
            .map(\.goalID)
        return Set(ids).count
    }

    /// 譟仙､ｩ闔ｷ蠕礼噪扈城ｪ鯉ｼ郁ｴｦ譛ｬ謖牙､ｩ豎・ｻ・・    func expEarned(on day: Date) -> Int {
        database.ledger
            .filter { calendar.isDate($0.at, inSameDayAs: day) }
            .reduce(0) { $0 + $1.amount }
    }
}
