//
//  MockData.swift
//  LetGoRunPet
//
//  第一周全部用假数据，不接数据库。队友直接调用下面的 mock 常量。
//

import Foundation

// MARK: - 数据模型

/// 任务
struct TaskItem: Identifiable {
    let id: String
    let title: String
    let subject: String
    let status: String      // "todo" | "done"
    let duration: String    // 预计时长，如 "45 分钟"（TodayView 行内要显示）
}

/// 宠物
struct PetInfo {
    let name: String
    let level: Int
    let exp: Int
    let maxExp: Int
    let happiness: Int
}

// MARK: - 假数据

/// 今日任务：4 条，其中 1 条已完成
let mockTasks: [TaskItem] = [
    TaskItem(id: "task-1", title: "高数第三章复习", subject: "数学", status: "todo", duration: "45 分钟"),
    TaskItem(id: "task-2", title: "英语单词打卡", subject: "英语", status: "done", duration: "20 分钟"),
    TaskItem(id: "task-3", title: "数据结构作业", subject: "计算机", status: "todo", duration: "50 分钟"),
    TaskItem(id: "task-4", title: "概率论错题整理", subject: "数学", status: "todo", duration: "30 分钟")
]

/// 宠物：小跑 Lv.3，经验 60/100，快乐值 80
let mockPet = PetInfo(name: "小跑", level: 3, exp: 60, maxExp: 100, happiness: 80)

