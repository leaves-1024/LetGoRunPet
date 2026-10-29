//
//  AppStore.swift
//  LetGoRunPet
//
//  全局状态总管：任务 + 宠物。iOS 16 用 ObservableObject + @Published。
//

import Foundation

/// 全局数据总管：统管任务列表和宠物状态。
/// View 里用 @StateObject 持有（App 入口）+ @EnvironmentObject 注入。
final class AppStore: ObservableObject {

    /// 今日任务（初始数据来自 MockData.mockTasks）
    @Published var tasks: [TaskItem]

    /// 宠物状态（初始数据来自 MockData.mockPet）
    @Published var pet: PetInfo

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
        addExp(10)
    }

    // MARK: - 专注

    /// 专注结束：+15 exp（小于 1 分钟的无效会话不加）
    func finishFocusSession(minutes: Int) {
        guard minutes > 0 else { return }
        addExp(15)
    }

    // MARK: - 经验与升级

    /// 加经验：经验满 maxExp 升 1 级，多余经验归零。
    /// （想保留溢出经验的话，把 `newExp = 0` 换成 `newExp -= pet.maxExp` 即可）
    private func addExp(_ amount: Int) {
        guard amount > 0 else { return }

        var newLevel = pet.level
        var newExp = pet.exp + amount
        if newExp >= pet.maxExp {
            newLevel += 1
            newExp = 0   // 多余归零
        }

        pet = PetInfo(name: pet.name,
                      level: newLevel,
                      exp: newExp,
                      maxExp: pet.maxExp,
                      happiness: pet.happiness)
    }
}
