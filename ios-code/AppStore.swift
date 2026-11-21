//
//  AppStore.swift
//  LetGoRunPet
//
//  全局状态总管：任务 + 宠物 + 统计口径。
//  升级后它只做两件事：把 UI 的旧接口转发到 ExpStore，以及维护宠物名字 / 快乐值。
//  经验、等级、专注、完成数一律由 ExpStore 从事件表现场派生，这里不再自己记数，
//  因此不会出现"两个地方各记一份、越用越对不上"的问题。
//

import Foundation
import Combine

/// 一次任务完成的记录（保留给旧接口，实际统计走 ExpStore 的目标完成事件）
struct CompletionRecord: Identifiable {
    let id = UUID()
    let taskID: String
    let date: Date
}

/// 一次专注会话（旧的轻量结构，保留给外部兼容；权威数据在 ExpStore）
struct FocusSession: Identifiable {
    let id = UUID()
    let date: Date
    let minutes: Int
    let taskID: String?
}

final class AppStore: ObservableObject {

    /// 数据层唯一入口
    let exp = ExpStore.shared

    /// 今日任务（初始数据来自 MockData.mockTasks）
    @Published var tasks: [TaskItem]

    /// 宠物名字（可改，存 UserDefaults）
    @Published private(set) var petName: String

    /// 快乐值（0...100，存 UserDefaults）
    @Published private(set) var happiness: Int

    private var cancellables = Set<AnyCancellable>()

    private enum Keys {
        static let petName = "pet.name"
        static let happiness = "pet.happiness"
    }

    init() {
        self.tasks = mockTasks

        let defaults = UserDefaults.standard
        self.petName = defaults.string(forKey: Keys.petName) ?? "小跑"
        self.happiness = defaults.object(forKey: Keys.happiness) as? Int ?? 80

        // 数据层任何变化都转发给 UI（等级、经验、统计会跟着变）
        exp.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    // MARK: - 宠物（等级与经验由账本派生）

    var pet: PetInfo {
        let info = exp.levelInfo
        return PetInfo(name: petName,
                       level: info.level,
                       exp: info.exp,
                       maxExp: info.needed,
                       happiness: happiness)
    }

    // MARK: - 任务

    /// 完成任务：todo → done 时宠物 +10 exp（账本幂等，同一任务不会重复加）。
    @discardableResult
    func completeTask(taskID: String) -> Int {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }),
              tasks[index].status == "todo" else { return 0 }

        let old = tasks[index]
        tasks[index] = TaskItem(id: old.id,
                                title: old.title,
                                subject: old.subject,
                                status: "done",
                                duration: old.duration)

        let awarded = exp.completeTask(taskID: taskID)
        if awarded > 0 { changeHappiness(by: 3) }
        return awarded
    }

    // MARK: - 专注

    /// 新接口：起止时间结算（FocusView 用这个）。
    /// 返回本次实际获得的经验；不足 5 分钟或休息时为 0。
    @discardableResult
    func settleFocusSession(startedAt: Date,
                            endedAt: Date = Date(),
                            kind: SessionKind = .focus,
                            endReason: EndReason = .completed,
                            goalID: UUID? = nil) -> Int {
        let awarded = exp.settleFocusSession(startedAt: startedAt,
                                             endedAt: endedAt,
                                             kind: kind,
                                             endReason: endReason,
                                             goalID: goalID)
        if awarded > 0 { changeHappiness(by: 5) }
        return awarded
    }

    /// 旧接口：按分钟数结算（等价于"刚刚结束了一场 N 分钟的专注"）
    @discardableResult
    func finishFocusSession(minutes: Int, taskID: String? = nil) -> Int {
        guard minutes >= 1 else { return 0 }
        let end = Date()
        let start = end.addingTimeInterval(-Double(minutes) * 60)
        return settleFocusSession(startedAt: start, endedAt: end)
    }

    // MARK: - 统计（口径统一走 ExpStore）

    /// 某天完成的目标数（同一目标同一天只算一次）
    func completionCount(on day: Date) -> Int {
        exp.completedGoalCount(on: day)
    }

    /// 某天的真实专注分钟（含前 5 分钟热身）
    func focusMinutes(on day: Date) -> Int {
        exp.focusMinutes(on: day)
    }

    // MARK: - 快乐值

    /// 调整快乐值，范围锁定在 0...100
    func changeHappiness(by amount: Int) {
        let newValue = min(100, max(0, happiness + amount))
        guard newValue != happiness else { return }
        happiness = newValue
        UserDefaults.standard.set(newValue, forKey: Keys.happiness)
    }

    // MARK: - 宠物改名

    func renamePet(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        petName = trimmed
        UserDefaults.standard.set(trimmed, forKey: Keys.petName)
    }

    /// 「我的 → 删除我的数据」用：宠物名字与快乐值回到初始值。
    /// 这两项存在 UserDefaults 里，不在 ExpStore 的账本中，所以要单独清。
    func resetPetState() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: Keys.petName)
        defaults.removeObject(forKey: Keys.happiness)

        petName = "小跑"
        happiness = 80
    }
}
