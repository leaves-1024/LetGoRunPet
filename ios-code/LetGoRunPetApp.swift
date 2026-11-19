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
    @AppStorage("appLanguage") private var appLanguage = "zh-Hant"
    @AppStorage("appTheme") private var appTheme = AppTheme.garden.rawValue

    var body: some View {
        ContentView()
            .environment(\.locale, Locale(identifier: appLanguage))
            .id("\(appLanguage)-\(appTheme)")
            .onAppear {
                ThemeManager.shared.apply(appTheme)
            }
            .onChange(of: appTheme) { newValue in
                ThemeManager.shared.apply(newValue)
            }
    }
}
