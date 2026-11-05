//
//  ContentView.swift
//  LetGoRunPet
//
//  Content page（By Chin Ho Yin）
//
import SwiftUI

// MARK: - ContentView（TabView）

struct ContentView: View {
    var body: some View {
        TabView {
            TodayTabView()
                .tabItem {
                    Image(systemName: "sun.max.fill")
                    Text("Today")
                }

            FocusView()
                .tabItem {
                    Image(systemName: "timer")
                    Text("专注")
                }

            // 3. 地点
            MapView()
                .tabItem {
                    Image(systemName: "map.fill")
                    Text("地点")
                }

            // 4. 伙伴（宠物页）
            PetView()
                .tabItem {
                    Image(systemName: "pawprint.fill")
                    Text("伙伴")
                }

            // 5. 统计
            StatsView()
                .tabItem {
                    Image(systemName: "chart.bar.fill")
                    Text("统计")
                }
        }
        .tint(Color.themeGreen)
    }
}

// MARK: - 今日 Tab（今日任务 + 目标合并，保持 5 个 Tab，避免触发系统 More 页）

struct TodayTabView: View {
    private enum Page: Hashable {
        case today, goals
    }

    @State private var page: Page = .today

    var body: some View {
        ZStack {
            Color.themeBg.ignoresSafeArea()

            VStack(spacing: 0) {
                Picker("", selection: $page) {
                    Text("今日").tag(Page.today)
                    Text("目标").tag(Page.goals)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 4)

                if page == .today {
                    TodayView()
                } else {
                    GoalsView()
                }
            }
        }
    }
}

// MARK: - 資料模型

struct Goal: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var time: Date
    var isDone: Bool = false
}

final class GoalStore: ObservableObject {
    @Published var goals: [Goal] = []
    private let storageKey = "goals.v1"

    init() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Goal].self, from: data)
        else { return }
        goals = decoded
    }

    func add(title: String, time: Date) {
        goals.append(Goal(title: title, time: time))
        save()
    }

    func toggle(_ goal: Goal) {
        guard let i = goals.firstIndex(where: { $0.id == goal.id }) else { return }
        goals[i].isDone.toggle()
        save()
    }

    func delete(_ goal: Goal) {
        goals.removeAll { $0.id == goal.id }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(goals) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

// MARK: - 目標頁

struct GoalsView: View {
    @StateObject private var store = GoalStore()
    @State private var showAddSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        progressCard

                        if store.goals.isEmpty {
                            emptyState
                        } else {
                            ForEach(store.goals) { goal in
                                GoalCard(goal: goal) {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        store.toggle(goal)
                                    }
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        withAnimation { store.delete(goal) }
                                    } label: {
                                        Label("刪除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle("我的目標")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .tint(Color.themeGreen)
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddGoalSheet { title, time in
                    withAnimation { store.add(title: title, time: time) }
                }
            }
        }
    }

    // MARK: 進度卡
    private var progressCard: some View {
        let done = store.goals.filter(\.isDone).count
        let total = store.goals.count
        let ratio = total == 0 ? 0.0 : Double(done) / Double(total)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(total == 0 ? "開始你的第一個目標" : "今日進度")
                        .font(.headline)
                        .foregroundStyle(Color.themeText)
                    Text(total == 0 ? "點右上角「＋」新增目標" : "已完成 \(done) / \(total)")
                        .font(.caption)
                        .foregroundStyle(Color.themeText.opacity(0.6))
                }
                Spacer()
                if total > 0 {
                    Text("\(Int(ratio * 100))%")
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.themeGreen)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.themeYellow.opacity(0.3))
                        .clipShape(Capsule())
                }
            }
            if total > 0 {
                ProgressView(value: ratio)
                    .tint(Color.themeGreen)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.themeBorder.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: 空狀態
    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "target")
                .font(.system(size: 40))
                .foregroundStyle(Color.themeGreen.opacity(0.6))
            Text("還沒有目標")
                .font(.subheadline.bold())
                .foregroundStyle(Color.themeText)
            Text("設定一個小目標，慢慢來就好 🍃")
                .font(.caption)
                .foregroundStyle(Color.themeText.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(Color.themeCard.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6]))
                .foregroundStyle(Color.themeBorder.opacity(0.5))
        )
    }
}

// MARK: - 單一目標卡

struct GoalCard: View {
    let goal: Goal
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onToggle) {
                ZStack {
                    if goal.isDone {
                        Circle()
                            .fill(Color.themeGreen)
                            .frame(width: 28, height: 28)
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Circle()
                            .strokeBorder(Color.themeBorder, lineWidth: 2)
                            .frame(width: 28, height: 28)
                    }
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                Text(goal.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(goal.isDone ? Color.themeText.opacity(0.5) : Color.themeText)
                    .strikethrough(goal.isDone, color: Color.themeText.opacity(0.5))

                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 11))
                    Text(timeText)
                        .font(.caption)
                }
                .foregroundStyle(goal.isDone ? Color.themeText.opacity(0.4) : Color.themeText.opacity(0.6))
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    goal.isDone ? Color.themeGreen.opacity(0.4) : Color.themeBorder.opacity(0.35),
                    lineWidth: 1
                )
        )
    }

    private var timeText: String {
        let cal = Calendar.current
        if cal.isDateInToday(goal.time) {
            return "今天 " + goal.time.formatted(date: .omitted, time: .shortened)
        }
        if cal.isDateInTomorrow(goal.time) {
            return "明天 " + goal.time.formatted(date: .omitted, time: .shortened)
        }
        return goal.time.formatted(date: .abbreviated, time: .shortened)
    }
}

// MARK: - 新增目標 Sheet

struct AddGoalSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var time = Date()

    let onSave: (String, Date) -> Void

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        // 名稱
                        VStack(alignment: .leading, spacing: 8) {
                            Text("目標名稱")
                                .font(.footnote.bold())
                                .foregroundStyle(Color.themeText.opacity(0.6))
                            TextField("例如：閱讀 30 分鐘", text: $title)
                                .foregroundStyle(Color.themeText)
                                .tint(Color.themeGreen)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.themeCard)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .strokeBorder(Color.themeBorder.opacity(0.35), lineWidth: 1)
                        )

                        // 時間
                        VStack(alignment: .leading, spacing: 8) {
                            Text("時間")
                                .font(.footnote.bold())
                                .foregroundStyle(Color.themeText.opacity(0.6))
                            DatePicker("",
                                       selection: $time,
                                       displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                                .tint(Color.themeGreen)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.themeCard)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .strokeBorder(Color.themeBorder.opacity(0.35), lineWidth: 1)
                        )
                    }
                    .padding(16)
                }
            }
            .navigationTitle("新增目標")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .tint(Color.themeText.opacity(0.7))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        onSave(trimmedTitle, time)
                        dismiss()
                    }
                    .bold()
                    .tint(Color.themeGreen)
                    .disabled(trimmedTitle.isEmpty)
                }
            }
        }
    }
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
