//
//  LetGoRunPetApp.swift
//  LetGoRunPet
//

import SwiftUI

@main
struct LetGoRunPetApp: App {
    @StateObject private var store = AppStore()

    init() {
        #if DEBUG
        // 截图用：`-forceSkin blonde` 在启动前就把皮肤定下来，
        // 比截图时再切皮肤可靠（切完要等图和动效都重绘）。
        let args = ProcessInfo.processInfo.arguments
        // 截图用：`-seedCustomSkin` 把内置灰模的三张图写成「自定义」皮肤，
        // 这样 CI 不用真的去相册选图，也能拍到自定义皮肤在跑。
        if args.contains("-seedCustomSkin") {
            CustomSkinLibrary.shared.seedFromDefaultPet()
        }
        if let index = args.firstIndex(of: "-forceBackup"), index + 1 < args.count,
           let times = Int(args[index + 1]) {
            // 自测用：`-forceBackup 9` 连备 9 份，验证「最多留 7 份」不用真攒 7 天
            for _ in 0..<max(1, times) {
                try? BackupService.shared.backupNow()
            }
        }
        if let index = args.firstIndex(of: "-forceSkin"), index + 1 < args.count {
            var id = args[index + 1]
            // 截图脚本里还写着 `-forceSkin custom`：自定义皮肤现在每套一个 id，
            // 认成「当前那套自定义皮肤」，否则会静默回落到橘猫。
            if id == "custom" {
                id = CustomSkinLibrary.shared.activeRecord
                    .map { SkinCatalog.customSkinID(recordID: $0.id) } ?? id
            }
            UserDefaults.standard.set(id, forKey: "selectedSkinID")
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

/// App-wide preferences: language + visual theme.
struct RootView: View {
    @StateObject private var router = AppRouter()

    /// 空字串＝跟隨系統；L10n.languageCode 會在空字串時回傳系統語言，
    /// 不要在 onAppear 把系統語言寫進來，否則之後改系統語言就不會跟隨了。
    @AppStorage("appLanguage") private var appLanguage = ""
    @AppStorage("appTheme") private var appTheme = AppTheme.garden.rawValue

    var body: some View {
        ContentView()
            .environmentObject(router)
            .environment(\.locale, Locale(identifier: L10n.languageCode))
            .id("\(appLanguage)-\(appTheme)")
            .onAppear {
                ThemeManager.shared.apply(appTheme)
            }
            .onChange(of: appTheme) { newValue in
                ThemeManager.shared.apply(newValue)
            }
            .onAppear {
                // 每天自动备一份本机备份：救手滑删数据，不救卸载（卸载会连 Documents 一起删）
                BackupService.shared.backupIfNeededToday()
            }
            .onAppear {
                #if DEBUG
                // 录屏用：simctl 没法注入点击，所以 `-autoTour` 由 App 自己把页面走一遍，
                // 外面的 recordVideo 只负责把屏幕录下来。
                if ProcessInfo.processInfo.arguments.contains("-autoTour") {
                    Task { await runAutoTour() }
                }
                #endif
            }
    }

    #if DEBUG
    /// 自动巡演：五个 Tab 各停几秒，伙伴页里顺带换皮肤、点一下身体。
    /// 只在 `-autoTour` 时跑，正常启动完全不触发。
    private func runAutoTour() async {
        func wait(_ seconds: Double) async {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
        func skin(_ id: String) {
            UserDefaults.standard.set(id, forKey: "selectedSkinID")
        }

        await wait(1.0)

        router.tab = .today
        await wait(4.0)

        router.tab = .focus
        await wait(4.5)

        router.tab = .places
        await wait(5.0)

        router.tab = .pet
        skin("cat")
        await wait(3.5)
        NotificationCenter.default.post(name: .debugPetTap, object: nil)
        await wait(3.0)

        skin("official")
        await wait(3.5)
        skin("blonde")
        await wait(3.5)
        skin("frieren")
        await wait(3.5)

        router.tab = .me
        await wait(5.0)

        router.tab = .today
    }
    #endif
}

#if DEBUG
extension Notification.Name {
    /// 录屏/演示用：让伙伴页当作被点了一下身体
    static let debugPetTap = Notification.Name("letgorunpet.debugPetTap")
}
#endif
