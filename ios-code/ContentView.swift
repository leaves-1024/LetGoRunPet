import SwiftUI

// MARK: - 優先級 Enum

enum Priority: String, CaseIterable, Identifiable, Comparable, Codable {
    case high = "高"
    case medium = "中"
    case low = "低"

    var id: String { self.rawValue }

    var title: String { L10n.string(rawValue) }

    static func < (lhs: Priority, rhs: Priority) -> Bool {
        let order: [Priority] = [.high, .medium, .low]
        guard let lhsIndex = order.firstIndex(of: lhs),
              let rhsIndex = order.firstIndex(of: rhs) else { return false }
        return lhsIndex < rhsIndex
    }

    var color: Color {
        switch self {
        case .high: return .red.opacity(0.8)
        case .medium: return .orange
        case .low: return .green.opacity(0.7)
        }
    }
}

// MARK: - 目標資料模型
// 說明：合併 Pun 的持久化欄位（subject / sourceMistakeID）與 Yin 的 sortIndex。
// 需 Hashable 才能用於 navigationDestination；需 Codable 才能存 UserDefaults。

struct Goal: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var title: String
    var estimatedMinutes: Int
    var startTime: Date
    var endTime: Date
    var priority: Priority
    var isCompleted: Bool
    var sortIndex: Int
    var subject: String
    var sourceMistakeID: String?

    init(id: UUID = UUID(),
         title: String,
         estimatedMinutes: Int,
         startTime: Date,
         endTime: Date,
         priority: Priority,
         isCompleted: Bool = false,
         sortIndex: Int = 0,
         subject: String = "",
         sourceMistakeID: String? = nil) {
        self.id = id
        self.title = title
        self.estimatedMinutes = estimatedMinutes
        self.startTime = startTime
        self.endTime = endTime
        self.priority = priority
        self.isCompleted = isCompleted
        self.sortIndex = sortIndex
        self.subject = subject
        self.sourceMistakeID = sourceMistakeID
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, estimatedMinutes, startTime, endTime, priority
        case isCompleted, sortIndex, subject, sourceMistakeID
    }

    /// 手写 decode：旧 JSON 少 key 也能正常读，不会整份丢。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        estimatedMinutes = try container.decodeIfPresent(Int.self, forKey: .estimatedMinutes) ?? 30
        startTime = try container.decodeIfPresent(Date.self, forKey: .startTime) ?? Date()
        endTime = try container.decodeIfPresent(Date.self, forKey: .endTime)
            ?? Date().addingTimeInterval(30 * 60)
        priority = try container.decodeIfPresent(Priority.self, forKey: .priority) ?? .medium
        isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        sortIndex = try container.decodeIfPresent(Int.self, forKey: .sortIndex) ?? 0
        subject = try container.decodeIfPresent(String.self, forKey: .subject) ?? ""
        sourceMistakeID = try container.decodeIfPresent(String.self, forKey: .sourceMistakeID)
    }
}

// MARK: - 跨頁通知（錯題本改了 Today，Today 立刻刷新）

extension Notification.Name {
    static let goalsDidChange = Notification.Name("letgorunpet.goalsDidChange")
}

// MARK: - 目標持久化（UserDefaults + JSON）

enum GoalStorage {
    private static let key = "goals.v1"

    static func load() -> [Goal] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([Goal].self, from: data) else {
            return []
        }
        return decoded
    }

    static func save(_ goals: [Goal]) {
        guard let data = try? JSONEncoder().encode(goals) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    /// 清空全部目标（「我的 → 删除我的数据」用）。
    static func deleteAll() {
        UserDefaults.standard.removeObject(forKey: key)
        NotificationCenter.default.post(name: .goalsDidChange, object: nil)
    }

    private static func mutate(_ body: (inout [Goal]) -> Void) {
        var goals = load()
        body(&goals)
        save(goals)
        NotificationCenter.default.post(name: .goalsDidChange, object: nil)
    }

    static func openTask(forMistakeID mistakeID: String) -> Goal? {
        load().first { $0.sourceMistakeID == mistakeID && !$0.isCompleted }
    }

    static func hasEverCreatedTask(forMistakeID mistakeID: String) -> Bool {
        load().contains { $0.sourceMistakeID == mistakeID }
    }

    @discardableResult
    static func addReviewTask(forMistakeID mistakeID: String,
                              title: String,
                              subject: String,
                              minutes: Int,
                              priority: Priority) -> Bool {
        if openTask(forMistakeID: mistakeID) != nil { return false }

        let now = Date()
        let goal = Goal(title: title,
                        estimatedMinutes: minutes,
                        startTime: now,
                        endTime: now.addingTimeInterval(TimeInterval(minutes * 60)),
                        priority: priority,
                        subject: subject,
                        sourceMistakeID: mistakeID)

        mutate { goals in
            goals.append(goal)
        }
        return true
    }

    static func removeOpenTask(forMistakeID mistakeID: String) {
        mutate { goals in
            goals.removeAll { $0.sourceMistakeID == mistakeID && !$0.isCompleted }
        }
    }

    /// 一次安排 1 / 3 / 7 / 14 天后的复习任务。未来任务不会出现在 Today，
    /// 但会显示在 Calendar；已存在的同一天任务会跳过。
    @discardableResult
    static func scheduleReviewPlan(forMistakeID mistakeID: String,
                                   title: String,
                                   subject: String,
                                   minutes: Int,
                                   priority: Priority) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let existing = load()
        let offsets = [1, 3, 7, 14]
        var additions: [Goal] = []

        for offset in offsets {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) else { continue }
            let alreadyThere = existing.contains {
                $0.sourceMistakeID == mistakeID && calendar.isDate($0.startTime, inSameDayAs: start)
            }
            guard !alreadyThere else { continue }

            additions.append(Goal(
                title: title,
                estimatedMinutes: minutes,
                startTime: start,
                endTime: start.addingTimeInterval(TimeInterval(minutes * 60)),
                priority: priority,
                sortIndex: (existing.map { $0.sortIndex }.max() ?? 0) + additions.count + 1,
                subject: subject,
                sourceMistakeID: mistakeID
            ))
        }

        guard !additions.isEmpty else { return 0 }
        mutate { goals in
            goals.append(contentsOf: additions)
        }
        return additions.count
    }
}

// MARK: - 主框架（5 個 Tab，保留原工程結構）

struct ContentView: View {
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        TabView(selection: $router.tab) {
            GoalsPageView()
                .tabItem {
                    Image(systemName: "sun.max")
                    Text(L10n.string("Today"))
                }
                .tag(AppRouter.Tab.today)

            FocusView()
                .tabItem {
                    Image(systemName: "timer")
                    Text(L10n.string("Focus"))
                }
                .tag(AppRouter.Tab.focus)

            MapView()
                .tabItem {
                    Image(systemName: "mappin.and.ellipse")
                    Text(L10n.string("Places"))
                }
                .tag(AppRouter.Tab.places)

            PetView()
                .tabItem {
                    Image(systemName: "pawprint")
                    Text(L10n.string("Pet"))
                }
                .tag(AppRouter.Tab.pet)

            ProfileView()
                .tabItem {
                    Image(systemName: "person.crop.circle")
                    Text(L10n.string("Me"))
                }
                .tag(AppRouter.Tab.me)
        }
        .tint(Color.themeGreen)
    }
}

// MARK: - Today 目標頁（Yin 新版 UI + Pun 的持久化／錯題橋接）

struct GoalsPageView: View {
    @EnvironmentObject var store: AppStore

    @State private var goals: [Goal] = GoalStorage.load()
    @State private var showingAddSheet = false
    @State private var showingCalendar = false
    @State private var selection = Set<Goal.ID>()
    @State private var filterOption: FilterOption = .all
    @State private var sortOption: SortOption = .manual

    @State private var searchText = ""
    @State private var editingGoal: Goal?
    @State private var path = NavigationPath()
    @State private var quotaMessage: String?

    @AppStorage("todayCompletedGoals") private var todayCompletedGoals: Int = 0
    @AppStorage("lastCompletedDate") private var lastCompletedDate: String = ""

    enum FilterOption: String, CaseIterable {
        case all = "全部"
        case uncompleted = "未完成"
        case completed = "已完成"
    }

    enum SortOption: String, CaseIterable {
        case manual = "手動"
        case priority = "優先級"
        case time = "時間"
    }

    var displayedGoals: [Goal] {
        // Today 只顯示今天的目標：未來 1/3/7/14 天的複習任務和過期任務留在 storage，
        // 不進清單（提前勾完成會偷跑經驗、推進複習輪次）。
        var filtered = todayGoals

        if !searchText.isEmpty {
            filtered = filtered.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
        }

        switch filterOption {
        case .all: break
        case .uncompleted: filtered = filtered.filter { !$0.isCompleted }
        case .completed: filtered = filtered.filter { $0.isCompleted }
        }

        switch sortOption {
        case .manual:
            filtered.sort { $0.sortIndex < $1.sortIndex }
        case .priority:
            filtered.sort { $0.priority < $1.priority }
        case .time:
            filtered.sort { $0.startTime < $1.startTime }
        }
        return filtered
    }

    var todayProgress: (completed: Int, total: Int, percentage: Double) {
        let total = todayGoals.count
        let completed = todayGoals.filter { $0.isCompleted }.count
        let percentage = total > 0 ? Double(completed) / Double(total) : 0
        return (completed, total, percentage)
    }

    /// Today 只显示今天的目标；未来/旧目标仍保留在 storage 里，不会丢。
    private var todayGoals: [Goal] {
        goals.filter { Calendar.current.isDateInToday($0.startTime) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Color(UIColor.systemGroupedBackground).ignoresSafeArea()

                VStack(spacing: 0) {
                    // 頂部：進度條與搜尋
                    VStack(spacing: 12) {
                        HStack {
                            Text("今日 \(todayProgress.completed)/\(todayProgress.total) 完成")
                                .font(.subheadline.bold())
                                .foregroundColor(.primary)
                            Spacer()
                        }
                        ProgressView(value: todayProgress.percentage)
                            .tint(.green)

                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(.gray)
                            TextField("搜尋目標...", text: $searchText)
                            if !searchText.isEmpty {
                                Button(action: { searchText = "" }) {
                                    Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                                }
                            }
                        }
                        .padding(8)
                        .background(Color.white)
                        .cornerRadius(10)
                    }
                    .padding()
                    .background(Color(UIColor.secondarySystemGroupedBackground))

                    // 篩選與排序
                    HStack {
                        Picker("篩選", selection: $filterOption) {
                            ForEach(FilterOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .tint(.green)
                        Spacer()
                        Picker("排序", selection: $sortOption) {
                            ForEach(SortOption.allCases, id: \.self) { Text("按\($0.rawValue)").tag($0) }
                        }
                        .pickerStyle(.menu)
                        .tint(.green)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)

                    // 目標列表
                    if displayedGoals.isEmpty {
                        Spacer()
                        Text(goals.isEmpty ? "目前沒有目標"
                             : todayGoals.isEmpty ? "今天沒有目標" : "沒有符合的目標")
                            .foregroundColor(.gray)
                        Spacer()
                    } else {
                        List(selection: $selection) {
                            ForEach(displayedGoals) { goal in
                                GoalRowView(goal: goal, toggleCompletion: {
                                    toggleGoalCompletion(goal)
                                })
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    editingGoal = goal
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        deleteSingleGoal(goal)
                                    } label: {
                                        Label("刪除", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                    Button {
                                        path.append(goal)
                                    } label: {
                                        Label("專注", systemImage: "play.fill")
                                    }
                                    .tint(.green)

                                    Button {
                                        if !goal.isCompleted { toggleGoalCompletion(goal) }
                                    } label: {
                                        Label("完成", systemImage: "checkmark")
                                    }
                                    .tint(.blue)
                                }
                            }
                            .onDelete(perform: deleteGoal)
                            .onMove(perform: moveGoal)
                        }
                        .listStyle(.plain)
                    }
                }
            }
            .navigationTitle("我的目標")
            .navigationDestination(for: Goal.self) { goal in
                FocusView(goal: goal, goalID: goal.id)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingCalendar = true }) {
                        Image(systemName: "calendar")
                            .foregroundColor(.green)
                    }
                    .accessibilityLabel("Calendar")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    MistakeBookLauncher()
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    EditButton().tint(.green)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingAddSheet = true }) {
                        Image(systemName: "plus.circle.fill").foregroundColor(.green).font(.title2)
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    if !selection.isEmpty {
                        Button(role: .destructive, action: {
                            goals.removeAll { goal in selection.contains(goal.id) }
                            selection.removeAll()
                        }) {
                            Text("刪除選中 (\(selection.count))").foregroundColor(.red).bold()
                        }
                    }
                }
            }
            .sheet(isPresented: $showingCalendar) {
                CalendarHubView()
            }
            .sheet(isPresented: $showingAddSheet) {
                AddGoalView(existing: nil) { newGoal in
                    var goal = newGoal
                    goal.sortIndex = (goals.map { $0.sortIndex }.max() ?? 0) + 1
                    goals.append(goal)
                }
            }
            .sheet(item: $editingGoal) { goalToEdit in
                AddGoalView(existing: goalToEdit) { updatedGoal in
                    if let index = goals.firstIndex(where: { $0.id == updatedGoal.id }) {
                        goals[index] = updatedGoal
                    }
                }
            }
            .onChange(of: goals) { newGoals in
                GoalStorage.save(newGoals)
            }
            .onReceive(NotificationCenter.default.publisher(for: .goalsDidChange)) { _ in
                goals = GoalStorage.load()
            }
            .alert("經驗未發放", isPresented: Binding(
                get: { quotaMessage != nil },
                set: { if !$0 { quotaMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { quotaMessage = nil }
            } message: {
                Text(quotaMessage ?? "")
            }
        }
    }

    // MARK: - Functions
    func toggleGoalCompletion(_ goal: Goal) {
        guard let index = goals.firstIndex(where: { $0.id == goal.id }) else { return }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayString = formatter.string(from: Date())
        if lastCompletedDate != todayString {
            todayCompletedGoals = 0
            lastCompletedDate = todayString
        }

        let wasCompleted = goals[index].isCompleted
        goals[index].isCompleted.toggle()

        if goals[index].isCompleted {
            todayCompletedGoals += 1
            // 勾选完成 → 用今日额度 1:1 核销换经验（额度不够则完成但不发经验）
            _ = store.exp.redeemGoal(goalID: goals[index].id,
                                     estimatedMinutes: goals[index].estimatedMinutes)

            // 由错题生成的复习任务：完成时同步错题状态与复习经验。
            if let mistakeID = goals[index].sourceMistakeID,
               let completed = MistakeStore.completeReviewTask(mistakeID: mistakeID) {
                _ = store.exp.review(mistakeID: completed.0, round: completed.1)
            }
        } else if wasCompleted {
            todayCompletedGoals = max(0, todayCompletedGoals - 1)
            // 取消勾选不退还额度、不扣回经验（防刷）
        }
    }

    func deleteGoal(at offsets: IndexSet) {
        // displayedGoals 是每次 body 重算的 computed property；清單同時變動（打字搜尋、
        // 切換篩選）時用舊索引取值會 index out of range。先一次拍下 id，再按 id 刪。
        let visible = displayedGoals
        let ids = Set(offsets.compactMap { visible.indices.contains($0) ? visible[$0].id : nil })
        guard !ids.isEmpty else { return }
        goals.removeAll { ids.contains($0.id) }
    }

    func deleteSingleGoal(_ goal: Goal) {
        goals.removeAll { $0.id == goal.id }
    }

    func moveGoal(from source: IndexSet, to destination: Int) {
        guard sortOption == .manual else { return }

        // 拖的是「畫面上」的清單，可能被搜尋／篩選過；source / destination 是子集索引。
        // 直接拿去搬完整的 goals（以前的做法）會搬到隱藏的另一筆，看起來像「拖了沒反應」。
        // 這裡先換成 id，再按 id 插入，最後才重編既有順序。
        let visible = displayedGoals
        let movingIDs = source.compactMap { visible.indices.contains($0) ? visible[$0].id : nil }
        guard !movingIDs.isEmpty else { return }

        let moving = goals.filter { movingIDs.contains($0.id) }
        var rest = goals.filter { !movingIDs.contains($0.id) }

        // destination 是「移除被搬的列之後」的插入位置，用該位置那一筆當錨點；
        // 超過可見範圍（拖到最底）就放到整份 goals 的尾端。
        let remainingVisible = visible.filter { !movingIDs.contains($0.id) }
        let anchorID: UUID? = destination < remainingVisible.count
            ? remainingVisible[destination].id
            : nil
        if let anchorID = anchorID,
           let anchorIndex = rest.firstIndex(where: { $0.id == anchorID }) {
            rest.insert(contentsOf: moving, at: anchorIndex)
        } else {
            rest.insert(contentsOf: moving, at: rest.count)
        }

        for index in rest.indices {
            rest[index].sortIndex = index
        }
        goals = rest
    }
}

// MARK: - 列表單元

struct GoalRowView: View {
    let goal: Goal
    var toggleCompletion: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: toggleCompletion) {
                Image(systemName: goal.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(goal.isCompleted ? .green : .gray.opacity(0.5))
                    .font(.title2)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(goal.title)
                        .font(.headline)
                        .strikethrough(goal.isCompleted)
                        .foregroundColor(goal.isCompleted ? .gray : .primary)
                    Spacer()
                    Text(goal.priority.rawValue)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(goal.priority.color.opacity(0.2))
                        .foregroundColor(goal.priority.color)
                        .cornerRadius(8)
                }
                HStack {
                    Image(systemName: "clock")
                    Text("預計 \(goal.estimatedMinutes) 分鐘")
                    Spacer()
                    Text("\(goal.startTime.formatted(date: .omitted, time: .shortened))")
                }
                .font(.caption)
                .foregroundColor(.gray)
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - 新增/編輯目標頁面

struct AddGoalView: View {
    @Environment(\.dismiss) var dismiss
    var existing: Goal?
    var onSave: (Goal) -> Void

    @State private var title = ""
    @State private var estimatedMinutes = 30
    @State private var startTime = Date()
    @State private var endTime = Date().addingTimeInterval(3600)
    @State private var priority: Priority = .medium

    init(existing: Goal?, onSave: @escaping (Goal) -> Void) {
        self.existing = existing
        self.onSave = onSave

        if let existing = existing {
            _title = State(initialValue: existing.title)
            _estimatedMinutes = State(initialValue: existing.estimatedMinutes)
            _startTime = State(initialValue: existing.startTime)
            _endTime = State(initialValue: existing.endTime)
            _priority = State(initialValue: existing.priority)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("目標資訊")) {
                    TextField("目標標題", text: $title)
                    Picker("優先級", selection: $priority) {
                        ForEach(Priority.allCases) { p in Text(p.rawValue).tag(p) }
                    }
                }
                Section(header: Text("時間設定")) {
                    HStack {
                        Text("預計完成時間")
                        Spacer()
                        Stepper("\(estimatedMinutes) 分鐘", value: $estimatedMinutes, in: 5...300, step: 5)
                    }
                    DatePicker("開始時間", selection: $startTime, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("結束時間", selection: $endTime, in: startTime..., displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle(existing == nil ? "新增目標" : "編輯目標")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        var newGoal = Goal(
                            title: title.isEmpty ? "未命名目標" : title,
                            estimatedMinutes: estimatedMinutes,
                            startTime: startTime,
                            endTime: endTime,
                            priority: priority
                        )
                        if let existing = existing {
                            newGoal.id = existing.id
                            newGoal.isCompleted = existing.isCompleted
                            newGoal.sortIndex = existing.sortIndex
                            // 錯題生成的任務：編輯時不可把來源欄位洗掉
                            newGoal.subject = existing.subject
                            newGoal.sourceMistakeID = existing.sourceMistakeID
                        }
                        onSave(newGoal)
                        dismiss()
                    }
                    .disabled(title.isEmpty)
                }
            }
        }
    }
}
