//
//  AppStore.swift
//  LetGoRunPet
//
//  全局状态总管：任务 + 宠物。iOS 16 用 ObservableObject + @Published。
//

import Foundation

/// 一次任务完成的记录（Stats 按天统计用）
struct CompletionRecord: Identifiable {
    let id = UUID()
    let taskID: String
    let date: Date
}

/// 一次专注会话（Stats 按天统计用；taskID 为空表示无任务专注）
struct FocusSession: Identifiable {
    let id = UUID()
    let date: Date
    let minutes: Int
    let taskID: String?
}

/// 全局数据总管：统管任务列表和宠物状态。
/// View 里用 @StateObject 持有（App 入口）+ @EnvironmentObject 注入。
final class AppStore: ObservableObject {

    /// 今日任务（初始数据来自 MockData.mockTasks）
    @Published var tasks: [TaskItem]

    /// 宠物状态（初始数据来自 MockData.mockPet）
    @Published var pet: PetInfo

    /// 完成记录（只增不改，供 Stats 按天汇总）
    @Published private(set) var completionLog: [CompletionRecord] = []

    /// 专注记录（只增不改，供 Stats 按天汇总）
    @Published private(set) var focusSessions: [FocusSession] = []

    private let calendar = Calendar.current

    init() {
        self.tasks = mockTasks
        self.pet = mockPet
    }

    // MARK: - 任务

    /// 完成任务：todo → done 时宠物 +10 exp。
    /// 已完成的任务再调一次不会重复加经验；找不到任务也不加。
    func completeTask(taskID: String) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }),
              tasks[index].status == "todo" else { return }

        let old = tasks[index]
        tasks[index] = TaskItem(id: old.id,
                                title: old.title,
                                subject: old.subject,
                                status: "done",
                                duration: old.duration)
        completionLog.append(CompletionRecord(taskID: taskID, date: Date()))
        addExp(10)
        changeHappiness(by: 3)
    }

    // MARK: - 专注

    /// 专注结束：记录会话并 +15 exp。
    /// 防刷：不足 1 分钟不计；同一天累计超过 240 分钟的会话不再加经验。
    func finishFocusSession(minutes: Int, taskID: String? = nil) {
        guard minutes >= 1 else { return }

        let todayMinutes = focusSessions
            .filter { calendar.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.minutes }
        guard todayMinutes + minutes <= 240 else { return }

        focusSessions.append(FocusSession(date: Date(), minutes: minutes, taskID: taskID))
        addExp(15)
        changeHappiness(by: 5)
    }

    // MARK: - 统计

    /// 某天完成的任务数。今天直接数当前已完成任务（含 MockData 初始完成的那条），
    /// 历史日期查完成记录。
    func completionCount(on day: Date) -> Int {
        if calendar.isDateInToday(day) {
            return tasks.filter { $0.status == "done" }.count
        }
        return completionLog.filter { calendar.isDate($0.date, inSameDayAs: day) }.count
    }

    /// 某天的专注总分钟数
    func focusMinutes(on day: Date) -> Int {
        focusSessions
            .filter { calendar.isDate($0.date, inSameDayAs: day) }
            .reduce(0) { $0 + $1.minutes }
    }

    // MARK: - 经验与升级

    /// 加经验：经验满 maxExp 升级，溢出经验保留（不会丢）。
    private func addExp(_ amount: Int) {
        guard amount > 0 else { return }

        var newLevel = pet.level
        var newExp = pet.exp + amount
        while newExp >= pet.maxExp {
            newExp -= pet.maxExp
            newLevel += 1
        }

        pet = PetInfo(name: pet.name,
                      level: newLevel,
                      exp: newExp,
                      maxExp: pet.maxExp,
                      happiness: pet.happiness)
    }

    /// 调整快乐值，范围锁定在 0...100
    private func changeHappiness(by amount: Int) {
        let newValue = min(100, max(0, pet.happiness + amount))
        guard newValue != pet.happiness else { return }

        pet = PetInfo(name: pet.name,
                      level: pet.level,
                      exp: pet.exp,
                      maxExp: pet.maxExp,
                      happiness: newValue)
    }
}
