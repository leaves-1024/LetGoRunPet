//
//  MistakeBookView.swift
//  LetGoRunPet
//
//  错题本列表 + 搜索 + 科目 / 标签筛选。
//  入口：把 `MistakeBookLauncher()` 放进 Today 的「今日任务」标题行即可，
//  它自己会负责 sheet，不需要改 Today 的其他逻辑。
//

import SwiftUI
import UIKit

struct MistakeBookView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @StateObject private var store = MistakeStore()

    @State private var selectedID: UUID?
    @State private var editorTarget: MistakeEditorTarget?
    @State private var searchText = ""
    @State private var statusFilter: MistakeStatusFilter = .all
    @State private var selectedSubject: String?
    @State private var selectedTag: String?

    var body: some View {
        ZStack {
            Color.themeBg.ignoresSafeArea()

            if let id = selectedID, let record = store.record(withID: id) {
                MistakeDetailView(store: store,
                                  record: record,
                                  onBack: {
                                      selectedID = nil
                                  },
                                  onEdit: {
                                      editorTarget = .edit(record)
                                  })
            } else {
                listScreen
            }
        }
        .tint(Color.themeGreen)
        .sheet(item: $editorTarget) { target in
            switch target {
            case .new:
                MistakeEditorView(store: store, existing: nil)
            case .edit(let record):
                MistakeEditorView(store: store, existing: record)
            }
        }
        .onChange(of: store.mistakes) { _ in
            if let id = selectedID, store.record(withID: id) == nil {
                selectedID = nil
            }
            // 選中的科目/標籤若已經不存在（最後一筆被刪或改科），要清掉，
            // 否則 chip 消失、列表卻一直顯示「沒有符合的錯題」。
            if let subject = selectedSubject, !store.allSubjects.contains(subject) {
                selectedSubject = nil
            }
            if let tag = selectedTag, !store.allTags.contains(tag) {
                selectedTag = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .mistakesDidChange)) { note in
            // 只有「別的 store 實例」寫盤才需要重讀；自己存檔再 reload 等於
            // 在 view update 中改 @Published，會噴 runtime 警告且白做一次 IO。
            if let sender = note.object as? MistakeStore, sender === store { return }
            store.reload()
        }
    }

    // MARK: - 列表页

    private var listScreen: some View {
        VStack(spacing: 0) {
            header
            searchBar
            if let error = store.lastError {
                Text(error)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundColor(Color.red.opacity(0.75))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
            statusRow
            subjectRow
            tagRow

            listContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color.themeText)
                    .frame(width: 34, height: 34)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text("错题本")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Text("\(store.mistakes.count) 条 · 待复习 \(store.dueCount) 条")
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.55))
            }

            Spacer(minLength: 0)

            Button {
                editorTarget = .new
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Color.themeCard)
                    .frame(width: 38, height: 38)
                    .background(Color.themeGreen)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.10), radius: 3, y: 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("新增错题")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color.themeBorder)

            TextField("搜索题目、备注、标签", text: $searchText)
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(Color.themeText)
                .disableAutocorrection(true)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(Color.themeBorder.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Color.themeCard)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.themeBorder.opacity(0.55), lineWidth: 1.3)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var statusRow: some View {
        HStack(spacing: 7) {
            ForEach(MistakeStatusFilter.allCases) { filter in
                MistakeFilterChip(title: filter.title,
                                  symbolName: filter.symbolName,
                                  isSelected: statusFilter == filter) {
                    statusFilter = filter
                }
            }

            Spacer(minLength: 2)

            if hasActiveFilters {
                Button("清除") {
                    clearFilters()
                }
                .font(.system(.caption, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeGreen)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var subjectRow: some View {
        if !store.allSubjects.isEmpty {
            filterScrollRow(label: "科目",
                            values: store.allSubjects,
                            selected: selectedSubject,
                            allTitle: "全部科目") { value in
                selectedSubject = value
            }
        }
    }

    @ViewBuilder
    private var tagRow: some View {
        if !store.allTags.isEmpty {
            filterScrollRow(label: "标签",
                            values: store.allTags,
                            selected: selectedTag,
                            allTitle: "全部标签") { value in
                selectedTag = value
            }
        }
    }

    private func filterScrollRow(label: String,
                                 values: [String],
                                 selected: String?,
                                 allTitle: String,
                                 onSelect: @escaping (String?) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.4))
                .frame(width: 28, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    MistakeFilterChip(title: allTitle,
                                      symbolName: nil,
                                      isSelected: selected == nil) {
                        onSelect(nil)
                    }

                    ForEach(values, id: \.self) { value in
                        MistakeFilterChip(title: value,
                                          symbolName: nil,
                                          isSelected: selected == value) {
                            onSelect(selected == value ? nil : value)
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var listContent: some View {
        if store.mistakes.isEmpty {
            MistakeEmptyState(systemName: "book.closed",
                              title: "还没有错题",
                              message: "把错题拍下来，或从相册选一张图；写下错因和标签，5 分钟就能存好。",
                              actionTitle: "添加第一道错题") {
                editorTarget = .new
            }
        } else if filteredMistakes.isEmpty {
            MistakeEmptyState(systemName: "line.3.horizontal.decrease.circle",
                              title: "没有符合条件的错题",
                              message: "试试换一个科目 / 标签，或清除搜索。",
                              actionTitle: "清除筛选") {
                clearFilters()
            }
        } else {
            ScrollView(showsIndicators: true) {
                LazyVGrid(columns: gridColumns, spacing: 9) {
                    ForEach(filteredMistakes) { record in
                        MistakeCardView(record: record,
                                        image: store.image(for: record)) {
                            selectedID = record.id
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 18)
            }
        }
    }

    /// 豎屏單欄；横屏 / iPad 兩欄，避免卡片被拉得太寬。
    private var gridColumns: [GridItem] {
        let useTwoColumns = horizontalSizeClass == .regular || verticalSizeClass == .compact
        let count = useTwoColumns ? 2 : 1
        return Array(repeating: GridItem(.flexible(), spacing: 9), count: count)
    }

    private var filteredMistakes: [MistakeRecord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return store.mistakes.filter { record in
            switch statusFilter {
            case .all:
                break
            case .needsReview:
                if !record.needsReview { return false }
            case .reviewed:
                if !record.isReviewed { return false }
            }

            if let selectedSubject = selectedSubject,
               record.displaySubject != selectedSubject {
                return false
            }

            if let selectedTag = selectedTag,
               !record.tags.contains(selectedTag) {
                return false
            }

            if !query.isEmpty && !record.searchableText.contains(query) {
                return false
            }

            return true
        }
        .sorted { lhs, rhs in
            if lhs.needsReview != rhs.needsReview {
                return lhs.needsReview
            }
            return lhs.createdAt > rhs.createdAt
        }
    }

    private var hasActiveFilters: Bool {
        !searchText.isEmpty || statusFilter != .all || selectedSubject != nil || selectedTag != nil
    }

    private func clearFilters() {
        searchText = ""
        statusFilter = .all
        selectedSubject = nil
        selectedTag = nil
    }
}

// MARK: - 筛选 chip

struct MistakeFilterChip: View {
    let title: String
    let symbolName: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbolName = symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: 9, weight: .bold))
                }
                Text(title)
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .lineLimit(1)
            }
            .foregroundColor(isSelected ? Color.themeCard : Color.themeText.opacity(0.7))
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(isSelected ? Color.themeGreen : Color.themeCard)
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.clear : Color.themeBorder.opacity(0.45),
                            lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 错题卡片

struct MistakeCardView: View {
    let record: MistakeRecord
    let image: UIImage?
    let onTap: () -> Void

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_HK")
        formatter.dateFormat = "M月d日"
        return formatter
    }()

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 11) {
                MistakeThumbnail(image: image)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(record.title)
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeText)
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        statusBadge
                    }

                    HStack(spacing: 4) {
                        Text(record.displaySubject)
                        Text("·")
                        Text(Self.dateFormatter.string(from: record.createdAt))
                    }
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))

                    if !record.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(record.note)
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.6))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }

                    if !record.tags.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(Array(record.tags.prefix(3)), id: \.self) { tag in
                                Text("#\(tag)")
                                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                                    .foregroundColor(Color.themeGreen)
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color.themeBorder.opacity(0.7))
            }
            .padding(10)
            .background(Color.themeCard)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(record.needsReview
                            ? Color.themeYellow.opacity(0.7)
                            : Color.themeBorder.opacity(0.4),
                            lineWidth: record.needsReview ? 1.4 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var statusBadge: some View {
        Text(record.needsReview ? "待复习" : "已复习")
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .foregroundColor(record.needsReview ? Color.themeText : Color.themeCard)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(record.needsReview ? Color.themeYellow : Color.themeGreen)
            .cornerRadius(6)
    }
}

// MARK: - 缩略图

struct MistakeThumbnail: View {
    let image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13)
                .fill(Color.themeBg)

            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Color.themeBorder)
            }
        }
        .frame(width: 74, height: 74)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(Color.themeBorder.opacity(0.35), lineWidth: 1)
        )
    }
}

// MARK: - 空状态

struct MistakeEmptyState: View {
    let systemName: String
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemName)
                .font(.system(size: 38, weight: .semibold))
                .foregroundColor(Color.themeGreen)
                .padding(.bottom, 2)

            Text(title)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Text(message)
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 16)

            Button(action: action) {
                Text(actionTitle)
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeCard)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.themeGreen)
                    .cornerRadius(11)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Today 的一行入口

/// 把这一行放进 Today 的「今日任务」标题 HStack，就会有一个错题本按钮 + sheet。
/// 不需要在 Today 里加 @State 或 NavigationView。
struct MistakeBookLauncher: View {
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Color.themeGreen)
                .frame(width: 36, height: 36)
                .background(Color.themeCard)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(Color.themeBorder.opacity(0.6), lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("错题本")
        .sheet(isPresented: $isPresented) {
            MistakeBookView()
        }
    }
}

// MARK: - Preview

struct MistakeBookView_Previews: PreviewProvider {
    static var previews: some View {
        MistakeBookView()
    }
}
