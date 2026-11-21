//
//  LetGoRunPetApp.swift
//  LetGoRunPet
//

import SwiftUI

@main
struct LetGoRunPetApp: App {
    @StateObject private var store = AppStore()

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
