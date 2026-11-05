//
//  TodayView.swift
//  LetGoRunPet
//
//  今日页（负责人：Yin）
//

import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var goalStore = GoalStore()
    @State private var showAddGoal = false

    var body: some View {
        ZStack {
            // 浅草绿背景
            Color.themeBg
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {

                    // 顶部宠物状态卡
                    petStatusCard

                    // 小标题
                    HStack {
                        Text("今日任务")
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)

                    // 任务列表
                    ForEach(store.tasks) { task in
                        taskRow(task)
                    }

                    // MARK: 我的目标（原目标页并进）
                    goalsHeader
                    goalsProgress

                    if goalStore.goals.isEmpty {
                        goalsEmptyState
                    } else {
                        ForEach(goalStore.goals) { goal in
                            GoalCard(goal: goal) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    goalStore.toggle(goal)
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    withAnimation { goalStore.delete(goal) }
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .sheet(isPresented: $showAddGoal) {
            AddGoalSheet { title, time in
                withAnimation { goalStore.add(title: title, time: time) }
            }
        }
    }

    // MARK: - 目标区

    private var goalsHeader: some View {
        HStack {
            Text("我的目标")
                .font(.system(.title2, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Spacer()

            Button {
                showAddGoal = true
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color.themeGreen)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }

    private var goalsProgress: some View {
        let done = goalStore.goals.filter(\.isDone).count
        let total = goalStore.goals.count

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(total == 0 ? "还没有目标，点右上角 + 添加" : "已完成 \(done) / \(total)")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))

                Spacer()

                if total > 0 {
                    Text("\(Int(Double(done) / Double(total) * 100))%")
                        .font(.system(.footnote, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeGreen)
                }
            }

            if total > 0 {
                ProgressView(value: Double(done), total: Double(total))
                    .tint(Color.themeGreen)
            }
        }
        .padding(14)
        .background(Color.themeCard)
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
        )
    }

    private var goalsEmptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "target")
                .font(.system(size: 32))
                .foregroundColor(Color.themeGreen.opacity(0.6))

            Text("設置一個小目標，慢慢來就好 🍃")
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(Color.themeCard.opacity(0.6))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6]))
                .foregroundStyle(Color.themeBorder.opacity(0.5))
        )
    }

    // MARK: - 宠物状态卡

    private var petStatusCard: some View {
        HStack(spacing: 14) {
            // 头像占位
            Text("🐾")
                .font(.system(size: 40))
                .frame(width: 72, height: 72)
                .background(Color.themeYellow)
                .cornerRadius(20)

            VStack(alignment: .leading, spacing: 6) {
                Text("\(store.pet.name)  Lv.\(store.pet.level)")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Text("快乐值 \(store.pet.happiness) · 今天也要加油呀")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.7))
            }

            Spacer()
        }
        .padding(16)
        .background(Color.themeCard)             // 奶油黄卡片
        .cornerRadius(24)                        // 大圆角
        .overlay(
            RoundedRectangle(cornerRadius: 24)   // 木色边框
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    // MARK: - 单条任务

    private func taskRow(_ task: TaskItem) -> some View {
        HStack(spacing: 12) {
            // 打勾按钮：点击切换完成状态（todo → done 时宠物 +10 exp）
            Button(action: {
                store.completeTask(taskID: task.id)
            }) {
                Image(systemName: task.status == "done" ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundColor(task.status == "done" ? Color.themeGreen : Color.themeBorder)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText)

                // 科目 · 时长
                HStack(spacing: 8) {
                    Text(task.subject)
                    Text("·")
                    Text(task.duration)
                }
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
            }

            Spacer()

            // 启动按钮
            Button(action: {
                // 第一周先不写逻辑，占位
            }) {
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.themeCard)
                    .frame(width: 40, height: 40)
                    .background(Color.themeGreen)
                    .cornerRadius(14)
            }
        }
        .padding(14)
        .background(Color.themeCard)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }
}

struct TodayView_Previews: PreviewProvider {
    static var previews: some View {
        TodayView()
            .environmentObject(AppStore())
    }
}
