//
//  ProfileView.swift
//  LetGoRunPet
//
//  隨ｬ 5 荳ｪ Tab・壹梧・逧・阪・//  莉･蜑崎ｿ吩ｸｪ菴咲ｽｮ蜿ｪ譛我ｸ荳ｪ扈溯ｮ｡蝗ｾ・檎鴫蝨ｨ蜷亥ｹｶ謌蝉ｸ蠑荳ｪ莠ｺ荳ｻ鬘ｵ・・//  譯｣譯・竊・譛ｬ蜻ｨ讎りｧ・竊・扈溯ｮ｡・亥性蜻ｨ蟇ｼ闊ｪ・俄・ 謌宣柄譌･蠢・竊・隶ｾ鄂ｮ縲・//
//  謇譛画焚蟄鈴・莉・ExpStore 豢ｾ逕滂ｼ碁｡ｵ髱｢譛ｬ霄ｫ荳榊ｭ倅ｻｻ菴慕ｻ溯ｮ｡蛟ｼ縲・//

import SwiftUI
import UIKit

struct ProfileView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var exp = ExpStore.shared
    @ObservedObject var account = AccountStore.shared

    @State private var showAccount = false

    @State private var showSettings = false
    @State private var showGrowthLog = false
    @State private var showClearConfirm = false
    @State private var exportedURL: URL?
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.themeBg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        profileCard
                        overviewGrid
                        HeatmapView()
                        StatsView(embedded: true)
                        settingsCard
                    }
                    .padding(20)
                }
            }
            .navigationTitle("謌醍噪")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Color.themeBg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(isPresented: $showGrowthLog) {
                GrowthLogView()
            }
            .sheet(isPresented: $showAccount) {
                AccountView()
            }
            .sheet(isPresented: $showSettings) {
                AppSettingsView()
            }
            .confirmationDialog("遑ｮ螳壽ｸ・勁謇譛牙ｭｦ荵謨ｰ謐ｮ・・,
                                isPresented: $showClearConfirm,
                                titleVisibility: .visible) {
                Button("貂・勁謨ｰ謐ｮ", role: .destructive) {
                    exp.resetAll()
                }
                Button("蜿匁ｶ・, role: .cancel) { }
            } message: {
                Text("荳捺ｳｨ隶ｰ蠖輔∫ｻ城ｪ瑚ｴｦ譛ｬ縲∵・髟ｿ譌･蠢鈴・莨壽ｸ・ｩｺ・御ｸ疲裏豕墓△螟阪る漠鬚俶悽荳守岼譬・ｸ榊女蠖ｱ蜩阪・)
            }
            .sheet(isPresented: $showShare) {
                if let exportedURL {
                    ShareSheet(items: [exportedURL])
                }
            }
        }
    }

    // MARK: - 譯｣譯亥今

    private var profileCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.themeCard)
                Circle()
                    .stroke(Color.themeBorder, lineWidth: 2)
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(Color.themeGreen)
            }
            .frame(width: 62, height: 62)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(store.pet.name)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)

                    Text("Lv.\(store.pet.level)")
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.themeGreen)
                        .cornerRadius(8)
                }

                ProgressView(value: progress)
                    .tint(Color.themeGreen)
                    .scaleEffect(x: 1, y: 1.4, anchor: .center)

                Text("\(store.pet.exp) / \(store.pet.maxExp) exp")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
            }
        }
        .padding(16)
        .background(Color.themeCard)
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    private var progress: Double {
        guard store.pet.maxExp > 0 else { return 0 }
        return min(1, max(0, Double(store.pet.exp) / Double(store.pet.maxExp)))
    }

    // MARK: - 譛ｬ蜻ｨ讎りｧ・
    private var overviewGrid: some View {
        let days = weekDays
        let minutes = days.reduce(0) { $0 + store.focusMinutes(on: $1) }
        let goals = days.reduce(0) { $0 + store.completionCount(on: $1) }
        let expGained = days.reduce(0) { $0 + store.exp.expEarned(on: $1) }

        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                   GridItem(.flexible(), spacing: 12)],
                         spacing: 12) {
            tile(title: "荳捺ｳｨ", value: "\(minutes)", unit: "蛻・帖")
            tile(title: "螳梧・逶ｮ譬・, value: "\(goals)", unit: "荳ｪ")
            tile(title: "闔ｷ蠕礼ｻ城ｪ・, value: "\(expGained)", unit: "exp")
            tile(title: "霑樒ｻｭ螟ｩ謨ｰ", value: "\(streak)", unit: "螟ｩ")
        }
    }

    private var weekDays: [Date] {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let today = Calendar.current.startOfDay(for: Date())
        let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// 霑樒ｻｭ螟ｩ謨ｰ・壻ｻ惹ｻ雁､ｩ・域・譏ｨ螟ｩ・牙ｾ蜑肴焚・瑚ｿ樒ｻｭ譛芽ｮｰ蠖慕噪螟ｩ謨ｰ
    private var streak: Int {
        let calendar = Calendar.current
        let daysWithEvents = Set(exp.database.ledger.map { calendar.startOfDay(for: $0.at) })
        guard !daysWithEvents.isEmpty else { return 0 }

        var day = calendar.startOfDay(for: Date())
        if !daysWithEvents.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day),
                  daysWithEvents.contains(yesterday) else { return 0 }
            day = yesterday
        }

        var count = 0
        while daysWithEvents.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    private func tile(title: String, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.string(title))
                .font(.system(.caption, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)

                Text(L10n.string(unit))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.themeCard)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    // MARK: - 隶ｾ鄂ｮ

    private var settingsCard: some View {
        VStack(spacing: 0) {
            row(icon: "person.crop.circle", title: "雍ｦ蜿ｷ", detail: account.identitySummary) {
                showAccount = true
            }

            divider

            row(icon: "paintbrush.fill", title: "隸ｭ險荳主､冶ｧ・, detail: "荳ｻ鬚・/ English") {
                showSettings = true
            }

            divider

            row(icon: "leaf.fill", title: "謌宣柄譌･蠢・, detail: "逵狗ｻ城ｪ御ｻ主頭譚･") {
                showGrowthLog = true
            }

            divider

            row(icon: "square.and.arrow.up", title: "蟇ｼ蜃ｺ謨ｰ謐ｮ", detail: "JSON 螟・ｻｽ") {
                exportData()
            }

            divider

            row(icon: "trash", title: "貂・勁謨ｰ謐ｮ", detail: "荳榊庄諱｢螟・, danger: true) {
                showClearConfirm = true
            }

            divider

            row(icon: "info.circle", title: "蜈ｳ莠・, detail: "LetGoRunPet ﾂｷ 隸ｾ遞矩｡ｹ逶ｮ", action: nil)
        }
        .background(Color.themeCard)
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.themeBorder, lineWidth: 2)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.themeBorder.opacity(0.4))
            .frame(height: 1)
            .padding(.leading, 52)
    }

    private func row(icon: String,
                     title: String,
                     detail: String,
                     danger: Bool = false,
                     action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(danger ? .red : Color.themeGreen)
                    .frame(width: 28, height: 28)
                    .background(Color.themeBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(L10n.string(title))
                    .font(.system(.subheadline, design: .rounded).weight(.medium))
                    .foregroundColor(danger ? .red : Color.themeText)

                Spacer()

                Text(L10n.string(detail))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.45))

                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color.themeBorder)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    // MARK: - 蟇ｼ蜃ｺ

    private func exportData() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(exp.database) else { return }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LetGoRunPet-backup.json")
        do {
            try data.write(to: url, options: .atomic)
            exportedURL = url
            showShare = true
        } catch {
            exportedURL = nil
        }
    }
}

/// 邉ｻ扈溷・莠ｫ髱｢譚ｿ・亥ｯｼ蜃ｺ JSON 逕ｨ・・struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}
