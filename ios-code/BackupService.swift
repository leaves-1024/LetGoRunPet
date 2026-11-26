//
//  BackupService.swift
//  LetGoRunPet
//
//  本机备份：把经验数据库（专注会话 / 经验账本 / 目标完成 / 复习记录）落成 JSON，
//  放在 Documents/Backups 下，最多留 7 份，可以一键恢复。
//
//  为什么是「同机备份」而不是云端：没有服务器，也不想为这件事申请账号权限。
//  代价要说清楚：Documents 跟着 App 一起删，所以这份备份救不了「卸载重装」，
//  只救「手滑删了数据」「想退回昨天」这类事。UI 上必须写明这一点，不能让人误以为是网盘。
//

import Foundation
import SwiftUI

// MARK: - 一份备份

struct BackupRecord: Identifiable, Equatable {
    let url: URL
    let createdAt: Date
    let bytes: Int

    var id: URL { url }

    var fileName: String { url.lastPathComponent }

    /// 「12.4 KB」这种人话，别把字节数直接摆出来
    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

// MARK: - 备份服务

final class BackupService: ObservableObject {

    static let shared = BackupService()

    /// 最多留几份，超出的按时间从旧到新删
    static let keepCount = 7

    /// 新的在前
    @Published private(set) var records: [BackupRecord] = []

    private let calendar = Calendar.current
    private let fileManager = FileManager.default

    private init() {
        refresh()
    }

    // MARK: - 路径

    /// 和 ExpStore 的 applicationSupport 分开放：备份是「过去的快照」，
    /// 不能和正在用的数据库混在一个目录里，免得哪天清理逻辑互相踩。
    private var directory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Backups", isDirectory: true)
    }

    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    // MARK: - 读

    var latest: BackupRecord? { records.first }

    /// 重新扫一遍目录。文件名不参与排序，一律按修改时间——手改过文件名也不会乱。
    func refresh() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let urls = try? fileManager.contentsOfDirectory(at: directory,
                                                              includingPropertiesForKeys: keys,
                                                              options: [.skipsHiddenFiles]) else {
            records = []
            return
        }

        records = urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { url in
                guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
                let date = values.contentModificationDate ?? Date.distantPast
                return BackupRecord(url: url, createdAt: date, bytes: values.fileSize ?? 0)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - 写

    /// 立刻备一份。备份的是当前数据库，编码格式和「导出数据」一致（ISO8601 日期），
    /// 所以这份文件也能直接拿去「导入数据」。
    @discardableResult
    func backupNow() throws -> BackupRecord {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let data = try Self.encode(ExpStore.shared.database)
        let stamp = Self.stampFormatter.string(from: Date())
        // 同一秒内连备两次（自测会这么干）文件名会撞，撞了就加序号，别覆盖
        var url = directory.appendingPathComponent("exp-backup-\(stamp).json")
        var suffix = 2
        while fileManager.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("exp-backup-\(stamp)-\(suffix).json")
            suffix += 1
        }
        try data.write(to: url, options: .atomic)

        let record = BackupRecord(url: url,
                                  createdAt: Date(),
                                  bytes: data.count)
        refresh()
        prune()
        return record
    }

    /// 启动时调用：今天已经有一份就不再写，避免每开一次 App 多一个文件。
    /// 返回是否真的写了一份。
    @discardableResult
    func backupIfNeededToday() -> Bool {
        if let latest, calendar.isDateInToday(latest.createdAt) {
            return false
        }
        return (try? backupNow()) != nil
    }

    /// 超出上限的旧备份删掉
    private func prune() {
        let overflow = records.dropFirst(Self.keepCount)
        guard !overflow.isEmpty else { return }
        for record in overflow {
            try? fileManager.removeItem(at: record.url)
        }
        refresh()
    }

    // MARK: - 恢复

    /// 用某份备份覆盖当前数据库。走到 ExpStore 已有的导入路径，
    /// 好处是版本检查、格式检查、旧数据留 .bak 全都不用重写。返回恢复后账本条数。
    @discardableResult
    func restore(_ record: BackupRecord) throws -> Int {
        try ExpStore.shared.importDatabase(from: record.url)
    }

    // MARK: - 清空

    /// 「删除我的数据」用：备份也一起删，否则删完还能从备份恢复回来，和「不可恢复」矛盾
    func deleteAll() {
        try? fileManager.removeItem(at: directory)
        records = []
    }

    // MARK: - 编码

    private static func encode(_ database: ExpDatabase) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(database)
    }
}

// MARK: - 备份页

struct BackupView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var backups = BackupService.shared

    /// 待确认恢复的那一份
    @State private var pending: BackupRecord?
    @State private var message: String?
    @State private var showMessage = false

    private var calendar: Calendar { Calendar.current }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        noticeCard
                        actionCard

                        if backups.records.isEmpty {
                            emptyCard
                        } else {
                            listCard
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(L10n.string("本机备份"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("完成")) { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Color.themeGreen)
                }
            }
            .confirmationDialog(restoreTitle,
                                isPresented: restoreBinding,
                                titleVisibility: .visible) {
                Button(L10n.string("恢复"), role: .destructive) { restorePending() }
                Button(L10n.string("取消"), role: .cancel) { pending = nil }
            } message: {
                Text(L10n.string("会用这份备份覆盖现在的专注记录与经验，当前数据会先留一份回滚文件。"))
            }
            .alert(L10n.string("本机备份"), isPresented: $showMessage) {
                Button(L10n.string("好"), role: .cancel) { }
            } message: {
                Text(message ?? "")
            }
        }
        .onAppear { backups.refresh() }
    }

    // MARK: - 说明

    private var noticeCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "iphone")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.themeGreen)

            Text(L10n.string("这些备份只存在这台设备上。卸载 App 会连备份一起删掉，所以它救不了「换机」——换机请用「导出数据」。"))
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .softCard(padding: 14, cornerRadius: 18)
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(latestText)
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText)

            Button {
                backupNow()
            } label: {
                Text(L10n.string("现在备份一次"))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeCard)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.themeGreen)
                    .cornerRadius(14)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("现在备份一次"))
        }
        .softCard(padding: 16, cornerRadius: 20)
    }

    private var latestText: String {
        guard let latest = backups.latest else { return L10n.string("还没有备份") }
        return L10n.format("最近一次：%@ · %@", "\(dateText(latest.createdAt))", "\(latest.sizeText)")
    }

    // MARK: - 列表

    private var listCard: some View {
        VStack(spacing: 0) {
            ForEach(backups.records) { record in
                HStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.themeGreen)
                        .frame(width: 26, height: 26)
                        .background(Color.themeBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(dateText(record.createdAt))
                            .font(.system(.footnote, design: .rounded).weight(.medium))
                            .foregroundColor(Color.themeText)

                        Text(record.sizeText)
                            .font(.system(.caption2, design: .rounded))
                            .foregroundColor(Color.themeText.opacity(0.5))
                    }

                    Spacer(minLength: 0)

                    Button(L10n.string("恢复")) { pending = record }
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeGreen)
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)

                if record.id != backups.records.last?.id {
                    Rectangle()
                        .fill(Color.themeHairline)
                        .frame(height: 1)
                        .padding(.leading, 54)
                }
            }
        }
        .softCard(padding: 0, cornerRadius: 20)
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Text(L10n.string("还没有备份"))
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .foregroundColor(Color.themeText.opacity(0.7))

            Text(L10n.string("每次启动 App 会自动备一份，也可以点上面的按钮立刻备。"))
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeTextSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    // MARK: - 动作

    private var restoreBinding: Binding<Bool> {
        Binding(get: { pending != nil },
                set: { if !$0 { pending = nil } })
    }

    private var restoreTitle: String {
        let when = pending.map { dateText($0.createdAt) } ?? L10n.string("这份备份")
        return L10n.format("恢复到 %@？", "\(when)")
    }

    private func backupNow() {
        do {
            let record = try BackupService.shared.backupNow()
            message = L10n.format("已备份（%@）。", "\(record.sizeText)")
        } catch {
            message = L10n.string("备份失败，稍后再试。")
        }
        showMessage = true
    }

    private func restorePending() {
        guard let record = pending else { return }
        pending = nil
        do {
            let count = try BackupService.shared.restore(record)
            message = L10n.format("已恢复 %@ 条经验记录。", "\(count)")
        } catch {
            message = error.localizedDescription
        }
        showMessage = true
    }

    // MARK: - 文案

    private func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        if calendar.isDateInToday(date) {
            formatter.dateFormat = L10n.string("今天 HH:mm")
        } else if calendar.isDateInYesterday(date) {
            formatter.dateFormat = L10n.string("昨天 HH:mm")
        } else {
            formatter.dateFormat = L10n.string("M 月 d 日 HH:mm")
        }
        return formatter.string(from: date)
    }
}
