import SwiftUI

// MARK: - 蜆ｪ蜈育ｴ・Enum

enum Priority: String, CaseIterable, Identifiable, Comparable, Codable {
    case high = "鬮・
    case medium = "荳ｭ"
    case low = "菴・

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

// MARK: - 逶ｮ讓呵ｳ・侭讓｡蝙・// 隱ｪ譏趣ｼ壼粋菴ｵ Pun 逧・戟荵・喧谺・ｽ搾ｼ・ubject / sourceMistakeID・芽・ Yin 逧・sortIndex縲・// 髴 Hashable 謇崎・逕ｨ譁ｼ navigationDestination・幃怙 Codable 謇崎・蟄・UserDefaults縲・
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

    /// 謇句・ decode・壽立 JSON 蟆・key 荵溯・豁｣蟶ｸ隸ｻ・御ｸ堺ｼ壽紛莉ｽ荳｢縲・    init(from decoder: Decoder) throws {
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

// MARK: - 霍ｨ鬆・夂衍・磯険鬘梧悽謾ｹ莠・Today・卦oday 遶句綾蛻ｷ譁ｰ・・
extension Notification.Name {
    static let goalsDidChange = Notification.Name("letgorunpet.goalsDidChange")
}

// MARK: - 逶ｮ讓呎戟荵・喧・・serDefaults + JSON・・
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

    /// 荳谺｡螳画賜 1 / 3 / 7 / 14 螟ｩ蜷守噪螟堺ｹ莉ｻ蜉｡縲よ悴譚･莉ｻ蜉｡荳堺ｼ壼・邇ｰ蝨ｨ Today・・    /// 菴・ｼ壽仞遉ｺ蝨ｨ Calendar・帛ｷｲ蟄伜惠逧・酔荳螟ｩ莉ｻ蜉｡莨夊ｷｳ霑・・    @discardableResult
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

// MARK: - 荳ｻ譯・楔・・ 蛟・Tab・御ｿ晉蕗蜴溷ｷ･遞狗ｵ先ｧ具ｼ・
struct ContentView: View {
    var body: some View {
        TabView {
            GoalsPageView()
                .tabItem {
                    Image(systemName: "sun.max.fill")
                    Text(L10n.string("Today"))
                }

            FocusView()
                .tabItem {
                    Image(systemName: "timer")
                    Text(L10n.string("Focus"))
                }

            MapView()
                .tabItem {
                    Image(systemName: "map.fill")
                    Text(L10n.string("Places"))
                }

            PetView()
                .tabItem {
                    Image(systemName: "pawprint.fill")
                    Text(L10n.string("Pet"))
                }

            ProfileView()
                .tabItem {
                    Image(systemName: "person.crop.circle")
                    Text(L10n.string("Me"))
                }
        }
        .tint(Color.themeGreen)
    }
}

// MARK: - Today 逶ｮ讓咎・ｼ・in 譁ｰ迚・UI + Pun 逧・戟荵・喧・城険鬘梧ｩ区磁・・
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
        case all = "蜈ｨ驛ｨ"
        case uncompleted = "譛ｪ螳梧・"
        case completed = "蟾ｲ螳梧・"
    }

    enum SortOption: String, CaseIterable {
        case manual = "謇句虚"
        case priority = "蜆ｪ蜈育ｴ・
        case time = "譎る俣"
    }

    var displayedGoals: [Goal] {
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

    /// Today 蜿ｪ譏ｾ遉ｺ莉雁､ｩ逧・岼譬・ｼ帶悴譚･/譌ｧ逶ｮ譬・ｻ堺ｿ晉蕗蝨ｨ storage 驥鯉ｼ御ｸ堺ｼ壻ｸ｢縲・    private var todayGoals: [Goal] {
        goals.filter { Calendar.current.isDateInToday($0.startTime) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Color(UIColor.systemGroupedBackground).ignoresSafeArea()

                VStack(spacing: 0) {
                    // 鬆るΚ・夐ｲ蠎ｦ譴晁・謳懷ｰ・                    VStack(spacing: 12) {
                        HStack {
                            Text(L10n.format("莉頑律 %lld/%lld 螳梧・", todayProgress.completed, todayProgress.total))
                                .font(.subheadline.bold())
                                .foregroundColor(.primary)
                            Spacer()
                        }
                        ProgressView(value: todayProgress.percentage)
                            .tint(.green)

                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(.gray)
                            TextField("謳懷ｰ狗岼讓・..", text: $searchText)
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

                    // 遽ｩ驕ｸ闊・賜蠎・                    HStack {
                        Picker("遽ｩ驕ｸ", selection: $filterOption) {
                            ForEach(FilterOption.allCases, id: \.self) { Text(L10n.string($0.rawValue)).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .tint(.green)
                        Spacer()
                        Picker("謗貞ｺ・, selection: $sortOption) {
                            ForEach(SortOption.allCases, id: \.self) { Text(L10n.string("謖・) + L10n.string($0.rawValue)).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .tint(.green)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)

                    // 逶ｮ讓吝・陦ｨ
                    if displayedGoals.isEmpty {
                        Spacer()
                        Text(goals.isEmpty ? "逶ｮ蜑肴ｲ呈怏逶ｮ讓・ : "豐呈怏隨ｦ蜷育噪逶ｮ讓・)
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
                                        Label("蛻ｪ髯､", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                    Button {
                                        path.append(goal)
                                    } label: {
                                        Label("蟆域ｳｨ", systemImage: "play.fill")
                                    }
                                    .tint(.green)

                                    Button {
                                        if !goal.isCompleted { toggleGoalCompletion(goal) }
                                    } label: {
                                        Label("螳梧・", systemImage: "checkmark")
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
            .navigationTitle("謌醍噪逶ｮ讓・)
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
                            Text("蛻ｪ髯､驕ｸ荳ｭ (\(selection.count))").foregroundColor(.red).bold()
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
            .alert("邯馴ｩ玲悴逋ｼ謾ｾ", isPresented: Binding(
                get: { quotaMessage != nil },
                set: { if !$0 { quotaMessage = nil } }
            )) {
                Button("遏･驕謎ｺ・, role: .cancel) { quotaMessage = nil }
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
            // 蜍ｾ騾牙ｮ梧・ 竊・逕ｨ莉頑律鬚晏ｺｦ 1:1 譬ｸ髞謐｢扈城ｪ鯉ｼ磯｢晏ｺｦ荳榊､溷・螳梧・菴・ｸ榊書扈城ｪ鯉ｼ・            let redeemResult = store.exp.redeemGoal(goalID: goals[index].id,
                                                    estimatedMinutes: goals[index].estimatedMinutes)
            if case .notEnoughQuota = redeemResult {
                quotaMessage = "莉頑律蜿ｯ逕ｨ蟆域ｳｨ鬘榊ｺｦ轤ｺ \(store.exp.availableMinutes) 蛻・据・梧悴螟 \(goals[index].estimatedMinutes) 蛻・据縲ら岼讓吝ｷｲ讓呵ｨ伜ｮ梧・・御ｽ・ｻ頑ｬ｡荳肴怎迯ｲ蠕礼ｶ馴ｩ暦ｼ帛・邏ｯ遨榊ｰ域ｳｨ鬘榊ｺｦ・悟・驥肴眠蜍ｾ驕ｸ蜊ｳ蜿ｯ蜈梧鋤縲・
            }

            // 逕ｱ髞咎｢倡函謌千噪螟堺ｹ莉ｻ蜉｡・壼ｮ梧・譌ｶ蜷梧ｭ･髞咎｢倡憾諤∽ｸ主､堺ｹ扈城ｪ後・            if let mistakeID = goals[index].sourceMistakeID,
               let completed = MistakeStore.completeReviewTask(mistakeID: mistakeID) {
                _ = store.exp.review(mistakeID: completed.0, round: completed.1)
            }
        } else if wasCompleted {
            todayCompletedGoals = max(0, todayCompletedGoals - 1)
            // 蜿匁ｶ亥鏡騾我ｸ埼霑倬｢晏ｺｦ縲∽ｸ肴殴蝗樒ｻ城ｪ鯉ｼ磯亟蛻ｷ・・        }
    }

    func deleteGoal(at offsets: IndexSet) {
        let goalsToDelete = offsets.map { displayedGoals[$0] }
        goals.removeAll { goal in goalsToDelete.contains(where: { $0.id == goal.id }) }
    }

    func deleteSingleGoal(_ goal: Goal) {
        goals.removeAll { $0.id == goal.id }
    }

    func moveGoal(from source: IndexSet, to destination: Int) {
        guard sortOption == .manual else { return }
        goals.move(fromOffsets: source, toOffset: destination)
        for index in goals.indices {
            goals[index].sortIndex = index
        }
    }
}

// MARK: - 蛻苓｡ｨ蝟ｮ蜈・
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
                    Text(goal.priority.title)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(goal.priority.color.opacity(0.2))
                        .foregroundColor(goal.priority.color)
                        .cornerRadius(8)
                }
                HStack {
                    Image(systemName: "clock")
                    Text("鬆占ｨ・\(goal.estimatedMinutes) 蛻・据")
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

// MARK: - 譁ｰ蠅・邱ｨ霈ｯ逶ｮ讓咎・擇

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
                Section(header: Text("逶ｮ讓呵ｳ・ｨ・)) {
                    TextField("逶ｮ讓呎ｨ咎｡・, text: $title)
                    Picker("蜆ｪ蜈育ｴ・, selection: $priority) {
                        ForEach(Priority.allCases) { p in Text(p.rawValue).tag(p) }
                    }
                }
                Section(header: Text("譎る俣險ｭ螳・)) {
                    HStack {
                        Text("鬆占ｨ亥ｮ梧・譎る俣")
                        Spacer()
                        Stepper("\(estimatedMinutes) 蛻・据", value: $estimatedMinutes, in: 5...300, step: 5)
                    }
                    DatePicker("髢句ｧ区凾髢・, selection: $startTime, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("邨先據譎る俣", selection: $endTime, in: startTime..., displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle(existing == nil ? "譁ｰ蠅樒岼讓・ : "邱ｨ霈ｯ逶ｮ讓・)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("蜿匁ｶ・) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("蜆ｲ蟄・) {
                        var newGoal = Goal(
                            title: title.isEmpty ? "譛ｪ蜻ｽ蜷咲岼讓・ : title,
                            estimatedMinutes: estimatedMinutes,
                            startTime: startTime,
                            endTime: endTime,
                            priority: priority
                        )
                        if let existing = existing {
                            newGoal.id = existing.id
                            newGoal.isCompleted = existing.isCompleted
                            newGoal.sortIndex = existing.sortIndex
                            // 骭ｯ鬘檎函謌千噪莉ｻ蜍呻ｼ夂ｷｨ霈ｯ譎ゆｸ榊庄謚贋ｾ・ｺ先ｬ・ｽ肴ｴ玲脂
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

