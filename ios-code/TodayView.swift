import SwiftUI

struct TodayView: View {
    private let tasks: [MockTask] = mockTasks

    var body: some View {
        NavigationStack {
            ZStack {
                Color.stage.ignoresSafeArea()

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(tasks) { task in
                            TaskCard(task: task)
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
}

// MARK: - 单条任务卡片

private struct TaskCard: View {
    let task: MockTask

    private var isDone: Bool { task.status == MockTask.done }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20))
                .foregroundStyle(isDone ? Color.accent : Color.rule)

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.body.weight(.medium))
                    .strikethrough(isDone, color: Color.textSecondary)
                    .foregroundStyle(isDone ? Color.textSecondary : Color.text)
                    .multilineTextAlignment(.leading)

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
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            Color.card,
            in: RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
        )
    }
}

#Preview {
    TodayView()
}
