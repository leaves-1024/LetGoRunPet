//
//  DeleteDataView.swift
//  LetGoRunPet
//
//  「删除我的数据」二次确认页。
//
//  以前有两个入口：「我的 → 清除数据」只清经验账本，「账号 → 删除本机档案」只清昵称头像。
//  两边都只删一半，用户很容易以为删干净了、其实还留着。现在合并成一个入口、一个动作：
//  专注与经验、本机档案、错题本、目标、宠物状态，一次全删，不可恢复。
//

import SwiftUI

struct DeleteDataView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppStore

    @State private var isDeleting = false

    var body: some View {
        ZStack {
            Color.themeBg.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 16)

                ZStack {
                    Circle()
                        .fill(Color.red.opacity(0.12))
                        .frame(width: 96, height: 96)

                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundColor(.red)
                }

                Text("您想要将您数据从该设备删除吗？")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 28)
                    .padding(.horizontal, 4)

                Text("您的数据将立即从该设备中移除，您的所有数据和进度都将丢失，并且我们无法恢复已删除的数据。")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    .padding(.horizontal, 4)

                Spacer(minLength: 28)

                Button {
                    deleteEverything()
                } label: {
                    Text("删除我的数据")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.red)
                        .cornerRadius(16)
                }
                .buttonStyle(.plain)
                .disabled(isDeleting)

                Button {
                    dismiss()
                } label: {
                    Text("返回")
                        .font(.system(.headline, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.themeCard)
                        .cornerRadius(16)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Color.themeBorder, lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
        }
        .interactiveDismissDisabled(isDeleting)
    }

    // MARK: - 真删

    /// 一次删掉本机上所有属于「我」的数据。
    /// 每一项都要有：漏一项就会出现「删了但还剩一半」的状态，比不删更让人困惑。
    private func deleteEverything() {
        guard !isDeleting else { return }
        isDeleting = true

        // 1. 专注记录 / 经验账本 / 成长日志
        ExpStore.shared.resetAll()

        // 2. 本机档案：profile.json + 自定义头像（Google 绑定跟着一起没）
        AccountStore.shared.deleteProfile()

        // 3. 错题本：mistakes.json + 图片目录
        //    MistakeStore 没有单例，这里临时建一个来复用它的删除逻辑；
        //    删完会发 .mistakesDidChange，正在显示的错题列表会跟着刷新。
        MistakeStore().deleteAll()

        // 4. 目标列表（含从错题本自动生成的复习任务）
        GoalStorage.deleteAll()

        // 5. 宠物名字与活力值（都存在 UserDefaults，不在账本里）
        store.resetPetState()
        EnergyStore.shared.reset()

        // 6. 地图收藏（存在 UserDefaults 的一个数组里）
        UserDefaults.standard.removeObject(forKey: "letgorunpet.map.favourites.v1")

        // 7. 自定义宠物图片：Document/PetCustom 下的三张 jpg
        deleteCustomPetImages()

        // 8. 留在 UserDefaults 里的其余状态
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "todayCompletedGoals")   // 旧版今日计数
        defaults.removeObject(forKey: "lastCompletedDate")
        defaults.removeObject(forKey: "pet.lastSeenLevel")     // 升级记忆
        defaults.removeObject(forKey: "lastOpenDate")          // 断签检测，不清会让宠物以为你离开过
        defaults.removeObject(forKey: "selectedSkinID")        // 皮肤选择回到出厂
        defaults.removeObject(forKey: "selectedDefaultSkin")
        defaults.removeObject(forKey: "customBodyPath")        // 自定义图片路径
        defaults.removeObject(forKey: "customHeadNormalPath")
        defaults.removeObject(forKey: "customHeadClickPath")

        dismiss()
    }

    /// 删掉「自定义宠物」存进沙盒的三张图。
    /// 这个功能目前在 PetView 里是关掉的，但用户以前存过的图也要一起清。
    private func deleteCustomPetImages() {
        let fileManager = FileManager.default
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        let directory = documents.appendingPathComponent("PetCustom", isDirectory: true)
        try? fileManager.removeItem(at: directory)
    }
}
