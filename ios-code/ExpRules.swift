import Foundation

/// 经验规则唯一来源（对应 docs/升级方案.md §1 口径表、§3 经验规则、§4 等级曲线、附录 A）
/// 约束：全部为纯函数 / 静态常量，不访问 UserDefaults、不读写文件、不依赖 SwiftUI，
/// 供 AppStore 调用，也便于直接做口径单测。
enum ExpRules {

    // MARK: - 常量

    /// §4.1 等级曲线公式版本号，公式或常量变动时自增
    static let ruleVersion = 1

    /// §1 / §3.1 会话前 5 分钟为热身，不计入有效额度
    static let warmupMinutes = 5

    /// §1 / §3.1 今日有效额度 E 的单日封顶（分钟）
    static let dailyFocusCapMinutes = 300

    /// §3.2 目标核销 M 的上限（分钟），与单日封顶对齐
    static let goalMinuteCap = 300

    /// §3.3 复习经验单日最多次数（≤50 EXP/日）
    static let reviewDailyCap = 10

    /// §3.3 复习轮次票面：round 1→2、2→3、3→4、4 及以上→5
    static let reviewExpTable = [2, 3, 4, 5]

    // MARK: - 专注

    /// §3.1 会话有效分钟：max(0, realMinutes − 5)，不足热身门槛整场为 0
    static func sessionEffectiveMinutes(realMinutes: Int) -> Int {
        max(0, realMinutes - warmupMinutes)
    }

    /// §1 / §3.1 本次专注可发经验：min(有效分钟, 剩余单日额度)，两侧各自不取负
    static func focusExp(sessionEffective: Int, todayAwarded: Int) -> Int {
        min(max(0, sessionEffective), max(0, dailyFocusCapMinutes - todayAwarded))
    }

    // MARK: - 等级

    /// §4.1 升下一级所需经验：round((30 × level^1.2 + 10) / 10) × 10，level 至少按 1 处理
    static func levelExpNeeded(_ level: Int) -> Int {
        let safeLevel = max(1, level)
        let raw = (30 * pow(Double(safeLevel), 1.2) + 10) / 10
        return Int(raw.rounded()) * 10
    }

    /// §4.3 同 levelExpNeeded(_:) 的带标签写法，兼容文档里的 expNeeded(for:) 调用风格
    static func levelExpNeeded(for level: Int) -> Int {
        levelExpNeeded(level)
    }

    /// §4.3 升级结算：逐级扣减，gain ≤ 0 时原封不动返回
    static func levelUp(level: Int, exp: Int, gain: Int) -> (level: Int, exp: Int) {
        guard gain > 0 else { return (level: level, exp: exp) }
        var newLevel = max(1, level)
        var newExp = exp + gain
        while newExp >= levelExpNeeded(newLevel) {
            newExp -= levelExpNeeded(newLevel)
            newLevel += 1
        }
        return (level: newLevel, exp: newExp)
    }

    // MARK: - 目标核销

    /// §3.2 目标核销：M = min(300, max(0, estimated))，可用额度够则 1:1 兑换 M 点经验
    static func goalRedeem(available: Int, estimatedMinutes: Int) -> (exp: Int, consumed: Int) {
        let m = min(goalMinuteCap, max(0, estimatedMinutes))
        guard m > 0, available >= m else { return (exp: 0, consumed: 0) }
        return (exp: m, consumed: m)
    }

    // MARK: - 复习

    /// §3.3 复习经验：round ≤ 0 记 0，1→2、2→3、3→4、4 及以上→5
    static func reviewExp(round: Int) -> Int {
        guard round > 0 else { return 0 }
        let index = min(round, reviewExpTable.count) - 1
        return reviewExpTable[index]
    }

    // MARK: - 幂等键（§5.1）

    /// §1 / §5.1 结算日键："yyyy-MM-dd"，时区取 calendar，locale 固定 en_US_POSIX
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// §3.1 / §5.1 专注会话幂等键："focus:<sessionID>"
    static func focusKey(sessionID: UUID) -> String {
        "focus:\(sessionID.uuidString)"
    }

    /// §3.2 / §5.1 目标核销幂等键（每目标每日一次）："goal:<goalID>:<yyyy-MM-dd>"
    static func goalKey(goalID: UUID, date: Date, calendar: Calendar = .current) -> String {
        "goal:\(goalID.uuidString):\(dayKey(date, calendar: calendar))"
    }

    /// §3.3 / §5.1 复习幂等键（每错题每轮一次）："review:<mistakeID>:<round>"
    static func reviewKey(mistakeID: UUID, round: Int) -> String {
        "review:\(mistakeID.uuidString):\(round)"
    }

    // MARK: - 调试自检

    #if DEBUG
    /// 附录 A 口径单测：返回所有不符合的用例描述，空数组 = 全过
    static func selfCheck() -> [String] {
        var failures: [String] = []

        func expect<T: Equatable>(_ useCase: String, _ actual: T, _ expected: T) {
            if actual != expected {
                failures.append("\(useCase)：期望 \(expected)，实际 \(actual)")
            }
        }

        // 附录 A §3.1：秒数整分钟向下取整后再扣热身门槛
        expect("expFocus 300 秒", sessionEffectiveMinutes(realMinutes: 300 / 60), 0)
        expect("expFocus 359 秒", sessionEffectiveMinutes(realMinutes: 359 / 60), 0)
        expect("expFocus 360 秒", sessionEffectiveMinutes(realMinutes: 360 / 60), 1)
        expect("expFocus 3900 秒", sessionEffectiveMinutes(realMinutes: 3900 / 60), 60)

        // 附录 A §1 §3.1：单日累计 400 分钟只发 300
        expect("expFocus 单日累计 400 分钟", focusExp(sessionEffective: 400, todayAwarded: 0), 300)
        expect("expFocus 已发满 300 后为 0", focusExp(sessionEffective: 60, todayAwarded: 300), 0)
        expect("expFocus 剩余 40 时只发 40", focusExp(sessionEffective: 60, todayAwarded: 260), 40)

        // 附录 A §3.2：目标核销 E=60 / M=60 与 M=61
        let redeem60 = goalRedeem(available: 60, estimatedMinutes: 60)
        expect("expGoal E=60 M=60 发放", redeem60.exp, 60)
        expect("expGoal E=60 M=60 消耗", redeem60.consumed, 60)
        let redeem61 = goalRedeem(available: 60, estimatedMinutes: 61)
        expect("expGoal E=60 M=61 发放", redeem61.exp, 0)
        expect("expGoal E=60 M=61 消耗", redeem61.consumed, 0)
        expect("expGoal 可用 59 目标 60 不发放", goalRedeem(available: 59, estimatedMinutes: 60).exp, 0)
        expect("expGoal M 封顶 300", goalRedeem(available: 500, estimatedMinutes: 400).exp, 300)
        expect("expGoal M=0 不发放", goalRedeem(available: 100, estimatedMinutes: 0).exp, 0)

        // 附录 A §3.2：同日重复勾选靠幂等键拦住，第二次发 0
        let goalID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let today = Date(timeIntervalSince1970: 1_700_000_000)
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(identifier: "UTC")!
        let goalKeyToday = goalKey(goalID: goalID, date: today, calendar: utcCalendar)
        expect("expGoal 同日重复勾选幂等键稳定", goalKey(goalID: goalID, date: today, calendar: utcCalendar), goalKeyToday)
        var goalLedger: Set<String> = []
        func redeemOnce(available: Int) -> Int {
            if goalLedger.contains(goalKeyToday) { return 0 }
            let result = goalRedeem(available: available, estimatedMinutes: 60)
            goalLedger.insert(goalKeyToday)
            return result.exp
        }
        expect("expGoal 同日重复勾选第一次", redeemOnce(available: 60), 60)
        expect("expGoal 同日重复勾选第二次", redeemOnce(available: 60), 0)

        // 附录 A §3.3：round 1..6 → 2,3,4,5,5,5
        let expectedReview = [2, 3, 4, 5, 5, 5]
        for (index, expected) in expectedReview.enumerated() {
            expect("expReview round=\(index + 1)", reviewExp(round: index + 1), expected)
        }
        expect("expReview round=0", reviewExp(round: 0), 0)
        expect("expReview round=-3", reviewExp(round: -3), 0)

        // 附录 A §3.3：同题同日第二次、requeue 后同轮都不得再计经验
        let mistakeID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        var reviewRoundLedger: Set<String> = []
        func reviewOnce(round: Int) -> Int {
            let key = reviewKey(mistakeID: mistakeID, round: round)
            if reviewRoundLedger.contains(key) { return 0 }
            reviewRoundLedger.insert(key)
            return reviewExp(round: round)
        }
        expect("expReview requeue 后同轮第一次", reviewOnce(round: 2), 3)
        expect("expReview requeue 后同轮第二次", reviewOnce(round: 2), 0)

        var reviewDayLedger: Set<String> = []
        func reviewSameDay(round: Int) -> Int {
            let dayLock = "\(mistakeID.uuidString)#\(dayKey(today, calendar: utcCalendar))"
            if reviewDayLedger.contains(dayLock) { return 0 }
            reviewDayLedger.insert(dayLock)
            return reviewExp(round: round)
        }
        expect("expReview 同题同日第二次第一次", reviewSameDay(round: 1), 2)
        expect("expReview 同题同日第二次第二次", reviewSameDay(round: 3), 0)

        // 附录 A §4 / §4.2：L1 / L2 / L10 → 40 / 80 / 490
        expect("level L1→L2", levelExpNeeded(1), 40)
        expect("level L2→L3", levelExpNeeded(2), 80)
        expect("level L3→L4", levelExpNeeded(3), 120)
        expect("level L10→L11", levelExpNeeded(10), 490)
        expect("level 传入 0 按 1 处理", levelExpNeeded(0), 40)
        expect("level 传入负数按 1 处理", levelExpNeeded(-5), 40)

        // §4.2 关键节点 L1..L10 逐行比对
        let levelTable = [40, 80, 120, 170, 220, 270, 320, 370, 430, 490]
        for (index, expected) in levelTable.enumerated() {
            expect("§4.2 L\(index + 1)", levelExpNeeded(index + 1), expected)
        }

        // 附录 A §4.2 达标验证：120 EXP 从 L1 应到 L3、余 0
        let upgraded = levelUp(level: 1, exp: 0, gain: 120)
        expect("level exp=120 从 L1 的等级", upgraded.level, 3)
        expect("level exp=120 从 L1 的余额", upgraded.exp, 0)

        // §4.3 gain ≤ 0 原样返回
        let unchanged = levelUp(level: 3, exp: 25, gain: 0)
        expect("level gain=0 等级不变", unchanged.level, 3)
        expect("level gain=0 经验不变", unchanged.exp, 25)
        let negativeGain = levelUp(level: 2, exp: 10, gain: -5)
        expect("level gain<0 等级不变", negativeGain.level, 2)
        expect("level gain<0 经验不变", negativeGain.exp, 10)

        // §5.1 幂等键格式
        expect("dayKey 格式", dayKey(today, calendar: utcCalendar), "2023-11-14")
        expect("focusKey 格式", focusKey(sessionID: goalID), "focus:00000000-0000-0000-0000-000000000001")
        expect("goalKey 格式", goalKeyToday, "goal:00000000-0000-0000-0000-000000000001:2023-11-14")
        expect("reviewKey 格式", reviewKey(mistakeID: mistakeID, round: 4), "review:00000000-0000-0000-0000-000000000002:4")

        return failures
    }
    #endif
}
