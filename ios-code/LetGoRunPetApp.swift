//
//  LetGoRunPetApp.swift
//  LetGoRunPet
//
//  Created by student on 29/10/2026.
//

import SwiftUI

@main
struct LetGoRunPetApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
