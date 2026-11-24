//
//  EnergyStore.swift
//  LetGoRunPet
//
//  活力值状态：只存一个当前值与上次结算时间，其余全部由 EnergyRules 现场算。
//  自然回归是懒加载的——没人打开 App 的时候不需要定时器，下次读的时候一次性补算。
//

import Foundation
import Combine

final class EnergyStore: ObservableObject {

    static let shared = EnergyStore()

    @Published private(set) var value: Int

    private let defaults: UserDefaults
    private var updatedAt: Date

    private enum Keys {
        static let value = "pet.energy.value"
        static let updatedAt = "pet.energy.updatedAt"
        static let gainedDay = "pet.energy.gainedDay"
        static let gained = "pet.energy.gained"
        static let petTapDay = "pet.energy.petTapDay"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let savedValue = defaults.object(forKey: Keys.value) as? Int
        let savedAt = defaults.object(forKey: Keys.updatedAt) as? Double
        self.value = EnergyRules.clamp(savedValue ?? EnergyRules.initialValue)
        self.updatedAt = savedAt.map { Date(timeIntervalSince1970: $0) } ?? Date()

        settleIfNeeded()
    }

    // MARK: - 读取

    var tier: EnergyTier { EnergyRules.tier(for: value) }

    /// 自然回归之后、还没写回之前的值（不产生副作用）
    func settledValue(at date: Date = Date()) -> Int {
        EnergyRules.settle(value, from: updatedAt, to: date)
    }

    /// 把上次结算到现在的自然回归补上。打开页面、回到前台时调用。
    func settleIfNeeded(at date: Date = Date()) {
        let next = EnergyRules.settle(value, from: updatedAt, to: date)
        guard next != value else {
            updatedAt = date
            defaults.set(date.timeIntervalSince1970, forKey: Keys.updatedAt)
            return
        }
        value = next
        updatedAt = date
        persist()
    }

    // MARK: - 写入

    /// 一次专注恢复的活力（不足 10 分钟不给）。返回实际增加的点数。
    @discardableResult
    func applyFocusGain(realMinutes: Int, at date: Date = Date()) -> Int {
        settleIfNeeded(at: date)
        let gain = EnergyRules.focusGain(realMinutes: realMinutes,
                                         todayGained: gainedToday(at: date))
        guard gain > 0 else { return 0 }
        value = EnergyRules.clamp(value + gain)
        updatedAt = date
        addGained(gain, at: date)
        persist()
        return gain
    }

    /// 每日首次点击宠物，返回实际增加的点数（当天已点过就是 0）
    @discardableResult
    func applyPetTap(at date: Date = Date()) -> Int {
        settleIfNeeded(at: date)
        let day = ExpRules.dayKey(date)
        guard defaults.string(forKey: Keys.petTapDay) != day else { return 0 }

        defaults.set(day, forKey: Keys.petTapDay)
        value = EnergyRules.clamp(value + EnergyRules.petTapGain)
        updatedAt = date
        persist()
        return EnergyRules.petTapGain
    }

    /// 升级时回满
    func refillToMax(at date: Date = Date()) {
        value = EnergyRules.upperBound
        updatedAt = date
        persist()
    }

    /// 删除我的数据时一并清掉
    func reset() {
        value = EnergyRules.initialValue
        updatedAt = Date()
        for key in [Keys.value, Keys.updatedAt, Keys.gainedDay, Keys.gained, Keys.petTapDay] {
            defaults.removeObject(forKey: key)
        }
        persist()
    }

    // MARK: - 单日恢复量

    private func gainedToday(at date: Date) -> Int {
        guard defaults.string(forKey: Keys.gainedDay) == ExpRules.dayKey(date) else { return 0 }
        return defaults.integer(forKey: Keys.gained)
    }

    private func addGained(_ gain: Int, at date: Date) {
        let day = ExpRules.dayKey(date)
        let total = defaults.string(forKey: Keys.gainedDay) == day
            ? defaults.integer(forKey: Keys.gained)
            : 0
        defaults.set(day, forKey: Keys.gainedDay)
        defaults.set(total + gain, forKey: Keys.gained)
    }

    private func persist() {
        defaults.set(value, forKey: Keys.value)
        defaults.set(updatedAt.timeIntervalSince1970, forKey: Keys.updatedAt)
    }
}
