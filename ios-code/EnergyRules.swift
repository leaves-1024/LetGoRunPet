//
//  EnergyRules.swift
//  LetGoRunPet
//
//  活力值（Energy）规则：纯函数，不持有状态。
//
//  设计：像人的状态一样自己起落
//  - 白天基线 60，夜里（22:00–06:00）基线 25，越接近基线走得越慢
//  - 高于基线会慢慢回落，不会一直兴奋；低于基线会自己回升，不用做什么来「救」
//  - 专注与摸头只是把它推高一点，过一段时间又回到当时的基线
//

import Foundation

enum EnergyTier {
    /// 80~100
    case energized
    /// 40~79
    case steady
    /// 20~39
    case sleepy
}

enum EnergyRules {

    static let lowerBound = 20
    static let upperBound = 100
    static let initialValue = 80

    /// 白天的自然落点
    static let dayBaseline = 60
    /// 夜里的自然落点：会慢慢困下来，天亮自己恢复
    static let nightBaseline = 25
    static let nightStartHour = 22
    static let nightEndHour = 6

    /// 每 4 小时走完与白天基线距离的一半
    static let dayHalfLife: TimeInterval = 4 * 3600
    /// 夜里落得更快：每 2 小时走完一半
    static let nightHalfLife: TimeInterval = 2 * 3600

    // 专注恢复
    static let focusMinMinutes = 10
    static let focusStepMinutes = 15
    static let focusStepGain = 5
    static let focusSessionCap = 20
    static let focusDailyCap = 40

    /// 每日首次点击宠物
    static let petTapGain = 5

    // 经验倍率：高活力有加成，低活力会削弱
    static let energizedMultiplier = 1.2
    static let steadyMultiplier = 1.0
    static let sleepyMultiplier = 0.8

    // MARK: - 数值

    static func clamp(_ value: Int) -> Int {
        min(upperBound, max(lowerBound, value))
    }

    /// 某个时刻的自然落点
    static func baseline(at date: Date, calendar: Calendar = .current) -> Int {
        let hour = calendar.component(.hour, from: date)
        let isNight = hour >= nightStartHour || hour < nightEndHour
        return isNight ? nightBaseline : dayBaseline
    }

    /// 从 from 到 to 之间自然回归后的值。
    /// 期间会跨过 22:00 / 06:00 的落点变化，所以按段累加。
    static func settle(_ value: Int, from: Date, to: Date, calendar: Calendar = .current) -> Int {
        guard to > from else { return clamp(value) }

        var current = clamp(value)
        var cursor = from
        var guardCount = 0

        while cursor < to, guardCount < 64 {
            guardCount += 1
            let base = baseline(at: cursor, calendar: calendar)
            let halfway = halfLife(at: cursor, calendar: calendar)
            let nextStop = min(nextBoundary(after: cursor, calendar: calendar) ?? to, to)
            current = settleSegment(current, from: cursor, to: nextStop, baseline: base, halfLife: halfway)
            cursor = nextStop
        }
        return clamp(current)
    }

    /// 夜里落得比白天快
    static func halfLife(at date: Date, calendar: Calendar = .current) -> TimeInterval {
        let hour = calendar.component(.hour, from: date)
        let isNight = hour >= nightStartHour || hour < nightEndHour
        return isNight ? nightHalfLife : dayHalfLife
    }

    static func tier(for value: Int) -> EnergyTier {
        if value >= 80 { return .energized }
        if value >= 40 { return .steady }
        return .sleepy
    }

    static func multiplier(for value: Int) -> Double {
        switch tier(for: value) {
        case .energized: return energizedMultiplier
        case .steady: return steadyMultiplier
        case .sleepy: return sleepyMultiplier
        }
    }

    /// 基础经验按活力打折或加成，四舍五入到整点
    static func exp(base: Int, value: Int) -> Int {
        guard base > 0 else { return 0 }
        return Int((Double(base) * multiplier(for: value)).rounded())
    }

    /// 一次专注恢复的活力：不足 10 分钟不给，每 15 分钟 +5，单次与单日都有上限
    static func focusGain(realMinutes: Int, todayGained: Int) -> Int {
        guard realMinutes >= focusMinMinutes else { return 0 }
        let steps = max(1, realMinutes / focusStepMinutes)
        let raw = min(steps * focusStepGain, focusSessionCap)
        let remaining = max(0, focusDailyCap - todayGained)
        return min(raw, remaining)
    }

    // MARK: - 内部分段

    private static func settleSegment(_ value: Int,
                                      from: Date,
                                      to: Date,
                                      baseline: Int,
                                      halfLife: TimeInterval) -> Int {
        let elapsed = to.timeIntervalSince(from)
        guard elapsed > 0 else { return value }
        let remaining = pow(0.5, elapsed / halfLife)
        return Int((Double(baseline) + (Double(value) - Double(baseline)) * remaining).rounded())
    }

    /// 下一个落点切换时刻（06:00 或 22:00）
    private static func nextBoundary(after date: Date, calendar: Calendar) -> Date? {
        let startOfDay = calendar.startOfDay(for: date)
        var candidates: [Date] = []
        for hour in [nightEndHour, nightStartHour] {
            if let same = calendar.date(byAdding: .hour, value: hour, to: startOfDay) {
                candidates.append(same)
            }
            if let tomorrow = calendar.date(byAdding: .hour, value: hour + 24, to: startOfDay) {
                candidates.append(tomorrow)
            }
        }
        return candidates.filter { $0 > date }.min()
    }

    // MARK: - 自检

    static func selfCheck() -> [String] {
        var failures: [String] = []
        func expect<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
            if actual != expected {
                failures.append("\(name)：得到 \(actual)，期望 \(expected)")
            }
        }

        // 固定用 GMT，避免机器时区影响
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        }

        let noon = date(2026, 1, 15, 12)
        let hours = { (n: Double) in noon.addingTimeInterval(n * 3600) }

        // 边界
        expect("夹取上限", clamp(130), 100)
        expect("夹取下限", clamp(3), 20)

        // 白天回落与回升
        expect("白天 100 过 4 小时", settle(100, from: noon, to: hours(4), calendar: calendar), 80)
        expect("白天 100 过 8 小时", settle(100, from: noon, to: hours(8), calendar: calendar), 70)
        expect("白天 20 过 4 小时", settle(20, from: noon, to: hours(4), calendar: calendar), 40)
        expect("白天落在基线", settle(dayBaseline, from: noon, to: hours(6), calendar: calendar), dayBaseline)
        expect("时间倒退不变", settle(90, from: noon, to: hours(-1), calendar: calendar), 90)

        // 跨到夜里会继续往下走
        let ninePM = date(2026, 1, 15, 21)
        expect("21 点后 3 小时跨夜", settle(60, from: ninePM, to: ninePM.addingTimeInterval(3 * 3600), calendar: calendar) < 60, true)

        // 深夜能进困倦档
        let midnight = date(2026, 1, 15, 23)
        let earlyMorning = date(2026, 1, 16, 2)
        let deepNight = settle(60, from: midnight, to: earlyMorning, calendar: calendar)
        expect("凌晨 2 点进困倦档（<40）", deepNight < 40, true)

        // 天亮自己回来
        let morning = date(2026, 1, 16, 10)
        expect("早上回到平稳档（≥40）", settle(deepNight, from: earlyMorning, to: morning, calendar: calendar) >= 40, true)

        // 落点判断
        expect("中午落点 60", baseline(at: noon, calendar: calendar), 60)
        expect("凌晨落点 25", baseline(at: date(2026, 1, 16, 2), calendar: calendar), 25)

        // 档位边界
        expect("80 元气", tier(for: 80), .energized)
        expect("79 平稳", tier(for: 79), .steady)
        expect("40 平稳", tier(for: 40), .steady)
        expect("39 困倦", tier(for: 39), .sleepy)
        expect("20 困倦", tier(for: 20), .sleepy)

        // 倍率
        expect("元气倍率", multiplier(for: 90), 1.2)
        expect("平稳倍率", multiplier(for: 60), 1.0)
        expect("困倦倍率", multiplier(for: 30), 0.8)

        // 经验换算（四舍五入）
        expect("25 分钟 × 1.2", exp(base: 25, value: 90), 30)
        expect("25 分钟 × 1.0", exp(base: 25, value: 60), 25)
        expect("25 分钟 × 0.8", exp(base: 25, value: 30), 20)
        expect("1 分钟不加成", exp(base: 1, value: 95), 1)
        expect("0 分钟还是 0", exp(base: 0, value: 95), 0)

        // 专注恢复
        expect("9 分钟不给", focusGain(realMinutes: 9, todayGained: 0), 0)
        expect("10 分钟给 5", focusGain(realMinutes: 10, todayGained: 0), 5)
        expect("30 分钟给 10", focusGain(realMinutes: 30, todayGained: 0), 10)
        expect("单次封顶 20", focusGain(realMinutes: 120, todayGained: 0), 20)
        expect("单日封顶 40", focusGain(realMinutes: 120, todayGained: 30), 10)
        expect("额度用完为 0", focusGain(realMinutes: 60, todayGained: 40), 0)

        return failures
    }
}
