import SwiftUI

// MARK: - 主框架（5 個 Tab）

struct ContentView: View {
    var body: some View {
        TabView {
            GoalsPageView()
                .tabItem {
                    Image(systemName: "sun.max.fill")
                    Text("Today")
                }

            FocusView()
                .tabItem {
                    Image(systemName: "timer")
                    Text("专注")
                }

            MapView()
                .tabItem {
                    Image(systemName: "map.fill")
                    Text("地点")
                }

            PetView()
                .tabItem {
                    Image(systemName: "pawprint.fill")
                    Text("伙伴")
                }

            StatsView()
                .tabItem {
                    Image(systemName: "chart.bar.fill")
                    Text("统计")
                }
        }
        .tint(Color.themeGreen)
    }
}

// MARK: - 3. 優先級 Enum
enum Priority: String, CaseIterable, Identifiable, Comparable, Codable {
    case high = "高"
    case medium = "中"
    case low = "低"
    
    var id: String { self.rawValue }
    
    static func < (lhs: Priority, rhs: Priority) -> Bool {
        let order: [Priority] = [.high, .medium, .low]
        guard let lhsIndex = order.firstIndex(of: lhs),
              let rhsIndex = order.firstIndex(of: rhs) else { return false }
        return lhsIndex < rhsIndex
    }
    
    // 配合 Cozy Deco 風格的標籤顏色 (使用你在 Theme.swift 定義的顏色)
    var color: Color {
        switch self {
        case .high: return .red.opacity(0.8)
        case .medium: return .themeYellow
        case .low: return .themeGreen
        }
    }
}

// MARK: - 4. 目標資料模型
struct Goal: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var estimatedMinutes: Int
    var startTime: Date
    var endTime: Date
    var priority: Priority
    var isCompleted: Bool = false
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
}

// MARK: - 5. 目標頁（隊友新版，作為 Today Tab 的內容）
struct GoalsPageView: View {
    @State private var goals: [Goal] = GoalStorage.load()
    @State private var showingAddSheet = false
    @State private var selection = Set<Goal.ID>()
    @State private var filterOption: FilterOption = .all
    @State private var sortOption: SortOption = .priority
    
    enum FilterOption: String, CaseIterable {
        case all = "全部"
        case uncompleted = "未完成"
        case completed = "已完成"
    }
    
    enum SortOption: String, CaseIterable {
        case priority = "優先級"
        case time = "時間"
    }
    
    var displayedGoals: [Goal] {
        var filtered = goals
        switch filterOption {
        case .all: break
        case .uncompleted: filtered = filtered.filter { !$0.isCompleted }
        case .completed: filtered = filtered.filter { $0.isCompleted }
        }
        
        switch sortOption {
        case .priority: filtered.sort { $0.priority < $1.priority }
        case .time: filtered.sort { $0.startTime < $1.startTime }
        }
        return filtered
    }
    
    @Environment(\.editMode) private var editMode 

    var body: some View {
        NavigationStack {
            ZStack {
                // 背景套用淺草綠
                Color.themeBg.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // 頂部篩選與排序列 (加上木色邊框)
                    HStack {
                        Picker("篩選", selection: $filterOption) {
                            ForEach(FilterOption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .tint(.themeGreen)
                        
                        Spacer()
                        
                        Picker("排序", selection: $sortOption) {
                            ForEach(SortOption.allCases, id: \.self) { Text("按\($0.rawValue)排序").tag($0) }
                        }
                        .pickerStyle(.menu)
                        .tint(.themeGreen)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(Color.themeCard)
                    .overlay(
                        Rectangle()
                            .frame(height: 1)
                            .foregroundColor(Color.themeBorder.opacity(0.5)),
                        alignment: .bottom
                    )
                    
                    // 目標列表
                    if displayedGoals.isEmpty {
                        Spacer()
                        Text("目前沒有目標")
                            .foregroundColor(.themeText.opacity(0.5))
                        Spacer()
                    } else {
                        List(selection: $selection) {
                            ForEach(displayedGoals) { goal in
                                GoalRowView(goal: goal, toggleCompletion: {
                                    if let index = goals.firstIndex(where: { $0.id == goal.id }) {
                                        goals[index].isCompleted.toggle()
                                    }
                                })
                                .listRowBackground(Color.clear) // 清除 List 預設背景
                                .listRowSeparator(.hidden)      // 隱藏分隔線
                                .padding(.vertical, 4)
                            }
                            .onDelete(perform: deleteGoal)
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle("我的目標")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                // 錯題本入口（原本掛在 TodayView，改到目標頁）
                ToolbarItem(placement: .navigationBarTrailing) {
                    MistakeBookLauncher()
                }

                // 新增：右上角的編輯按鈕
                ToolbarItem(placement: .navigationBarTrailing) {
                    EditButton()
                        .tint(.themeGreen)
                }
                
                // 原本的：右上角新增目標按鈕
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingAddSheet = true }) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.themeGreen)
                            .font(.title2)
                    }
                }
                
                // 👈 新增：底部的批量刪除按鈕 (只有在選取東西時才會出現)
                ToolbarItem(placement: .bottomBar) {
                    if !selection.isEmpty {
                        Button(role: .destructive, action: {
                            // 刪除選中的目標
                            goals.removeAll { goal in
                                selection.contains(goal.id)
                            }
                            // 刪除後清空選取狀態
                            selection.removeAll()
                        }) {
                            Text("刪除選中 (\(selection.count))")
                                .foregroundColor(.red)
                                .fontWeight(.bold)
                        }
                    }
                }
            }
            .toolbarBackground(Color.themeCard, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .sheet(isPresented: $showingAddSheet) {
                AddGoalView { newGoal in
                    goals.append(newGoal)
                }
            }
            .onChange(of: goals) { newGoals in
                GoalStorage.save(newGoals)
            }
        }
    }
    
    func deleteGoal(at offsets: IndexSet) {
        let goalsToDelete = offsets.map { displayedGoals[$0] }
        goals.removeAll { goal in
             goalsToDelete.contains(where: { $0.id == goal.id })
        }
    }
}

// MARK: - 6. 列表單元 (Cell) 視圖 (奶油黃卡片 + 木色邊框)
struct GoalRowView: View {
    let goal: Goal
    var toggleCompletion: () -> Void
    
    var body: some View {
        HStack(spacing: 16) {
            // 完成勾選框
            Button(action: toggleCompletion) {
                Image(systemName: goal.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(goal.isCompleted ? .themeGreen : .themeBorder)
                    .font(.title2)
            }
            .buttonStyle(.plain)
            
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(goal.title)
                        .font(.headline)
                        .strikethrough(goal.isCompleted, color: .themeText.opacity(0.5))
                        .foregroundColor(goal.isCompleted ? .themeText.opacity(0.5) : .themeText)
                    
                    Spacer()
                    
                    // 優先級標籤
                    Text(goal.priority.rawValue)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(goal.priority.color.opacity(0.2))
                        .foregroundColor(goal.priority.color)
                        .cornerRadius(8)
                }
                
                // 時間資訊
                // 時間資訊
                HStack {
                    Image(systemName: "clock")
                    Text("預計 \(goal.estimatedMinutes) 分鐘")
                    Spacer()
                    Text("\(goal.startTime.formatted(date: .omitted, time: .shortened)) - \(goal.endTime.formatted(date: .omitted, time: .shortened))")
                }
                .font(.caption)
                .foregroundColor(.themeText.opacity(0.7))
            } // 👈 這是 VStack 的結尾
            
            // 👇 請在 HStack 結束前，這裡加入跳轉按鈕 👇
            NavigationLink(destination: FocusView(goal: goal)) {
                Image(systemName: "play.circle.fill")
                    .foregroundColor(.themeGreen)
                    .font(.title2)
                    .padding(8)
            }
            .buttonStyle(.plain) // 避免影響整行點擊
        } // 👈 這是 HStack 的結尾
        .padding() // 卡片內距
        .background(Color.themeCard) // 卡片背景：奶油黃
        .cornerRadius(12) // 圓角
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.themeBorder.opacity(0.6), lineWidth: 1.5) // 木色邊框
        )
        .shadow(color: Color.themeText.opacity(0.05), radius: 3, x: 0, y: 2) // 柔和陰影
    }
}

// MARK: - 7. 新增目標頁面 (Sheet)
struct AddGoalView: View {
    @Environment(\.dismiss) var dismiss
    var onSave: (Goal) -> Void
    
    @State private var title = ""
    @State private var estimatedMinutes = 30
    @State private var startTime = Date()
    @State private var endTime = Date().addingTimeInterval(3600)
    @State private var priority: Priority = .medium
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea() // 背景淺草綠
                
                Form {
                    Section(header: Text("目標資訊").foregroundColor(.themeGreen)) {
                        TextField("目標標題", text: $title)
                            .foregroundColor(.themeText)
                        
                        Picker("優先級", selection: $priority) {
                            ForEach(Priority.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        .foregroundColor(.themeText)
                    }
                    .listRowBackground(Color.themeCard) // 區塊背景奶油黃
                    
                    Section(header: Text("時間設定").foregroundColor(.themeGreen)) {
                        HStack {
                            Text("預計完成時間")
                                .foregroundColor(.themeText)
                            Spacer()
                            Stepper("\(estimatedMinutes) 分鐘", value: $estimatedMinutes, in: 5...300, step: 5)
                                .foregroundColor(.themeText)
                        }
                        
                        DatePicker("開始時間", selection: $startTime, displayedComponents: [.date, .hourAndMinute])
                            .foregroundColor(.themeText)
                        
                        DatePicker("結束時間", selection: $endTime, in: startTime..., displayedComponents: [.date, .hourAndMinute])
                            .foregroundColor(.themeText)
                    }
                    .listRowBackground(Color.themeCard) // 區塊背景奶油黃
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("新增目標")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.themeCard, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(.themeBorder)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        let newGoal = Goal(
                            title: title.isEmpty ? "未命名目標" : title,
                            estimatedMinutes: estimatedMinutes,
                            startTime: startTime,
                            endTime: endTime,
                            priority: priority
                        )
                        onSave(newGoal)
                        dismiss()
                    }
                    .foregroundColor(.themeGreen)
                    .fontWeight(.bold)
                    .disabled(title.isEmpty)
                }
            }
        }
    }
}

