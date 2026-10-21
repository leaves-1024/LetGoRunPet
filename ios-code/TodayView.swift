import SwiftUI
import UIKit

struct TodayView: View {
    /// 用 @State 持有可变副本，勾选才有反馈（mockTasks 本身仍是只读假数据）
    @State private var tasks: [MockTask] = mockTasks

    private var doneCount: Int { tasks.filter(\.isDone).count }
    private var todoCount: Int { tasks.count - doneCount }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.stage.ignoresSafeArea()

                ScrollView {
                    LazyVStack(spacing: 10) {
                        summary

                        ForEach(tasks) { task in
                            TaskCard(task: task) {
                                toggle(task)
                            }
                        }
                    }
                    .padding(.horizontal, Layout.pagePadding)
                    .padding(.vertical, 12)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("今天")
        }
    }

    // MARK: - 顶部小结

    private var summary: some View {
        HStack(spacing: 6) {
            Text("还剩 \(todoCount) 项")
                .foregroundStyle(Color.text)

            Text("·")
                .foregroundStyle(Color.rule)

            Text("已完成 \(doneCount) 项")
                .foregroundStyle(Color.textSecondary)

            Spacer()
        }
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 4)
        .padding(.bottom, 2)
    }

    // MARK: - 勾选

    private func toggle(_ task: MockTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }

        Haptics.light()

        withAnimation(.spring(response: 0.34, dampingFraction: 0.68)) {
            tasks[index].status = tasks[index].isDone ? MockTask.todo : MockTask.done
        }
    }
}

// MARK: - 单条任务卡片

private struct TaskCard: View {
    let task: MockTask
    let onToggle: () -> Void

    private var isDone: Bool { task.isDone }

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                // 勾选框：完成时图标切换 + 弹一下
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isDone ? Color.accent : Color.rule)
                    .scaleEffect(isDone ? 1.08 : 1.0)

                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(isDone ? Color.textSecondary : Color.text)
                        .multilineTextAlignment(.leading)
                        // 用一根可动画的横线代替 .strikethrough()：
                        // 系统 strikethrough 无法插值，会硬切；overlay 的 scaleEffect 能跟着 spring 长出来。
                        .overlay(alignment: .center) {
                            Rectangle()
                                .fill(Color.textSecondary)
                                .frame(height: 1.2)
                                .scaleEffect(x: isDone ? 1 : 0, anchor: .leading)
                                .opacity(isDone ? 1 : 0)
                        }

                    Text(task.subject)
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                }

                Spacer(minLength: 8)

                // 未完成才给直达 Focus 的入口
                if !isDone {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accent)
                        .padding(8)
                        .background(Color.accent.opacity(0.12), in: Circle())
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .opacity(isDone ? 0.78 : 1)
            .background(
                Color.card,
                in: RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(task.subject) \(task.title)")
        .accessibilityValue(isDone ? "已完成" : "未完成")
    }
}

// MARK: - 触感反馈

private enum Haptics {
    static func light() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
    }
}

#Preview {
    TodayView()
}
