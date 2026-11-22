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
            CustomSkinStore.shared.seedFromDefaultPet()
        }
        if let index = args.firstIndex(of: "-forceSkin"), index + 1 < args.count {
            UserDefaults.standard.set(args[index + 1], forKey: "selectedSkinID")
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
    }
}
