import Foundation

// MARK: - 数据模型

struct MockTask: Identifiable {
    let id = UUID()
    let title: String
    let subject: String
    /// "todo" 或 "done"。用 var 是为了在 Today 页勾选时原地改，id 保持不变 → 动画才有连续性。
    var status: String

    var isDone: Bool { status == MockTask.done }
}

struct MockPet {
    let name: String
    let level: Int
    let exp: Int
    let maxExp: Int
    let happiness: Int
}

// MARK: - 状态常量（避免各处硬编码字符串）

extension MockTask {
    static let todo = "todo"
    static let done = "done"
}

// MARK: - 假数据

let mockTasks: [MockTask] = [
    MockTask(title: "复习三角函数公式表", subject: "数学", status: MockTask.todo),
    MockTask(title: "做 2023 Paper 2 Section A", subject: "数学", status: MockTask.todo),
    MockTask(title: "背 Unit 5 单词 30 个", subject: "英文", status: MockTask.done),
    MockTask(title: "整理错题本：力学三题", subject: "物理", status: MockTask.todo)
]

let mockPet = MockPet(
    name: "小跑",
    level: 3,
    exp: 240,
    maxExp: 300,
    happiness: 82
)
