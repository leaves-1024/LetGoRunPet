//
//  AppRouter.swift
//  LetGoRunPet
//
//  全局路由：Tab 选中项 + 轻量跳转（我的页宠物小卡 → 伙伴页）。
//

import Combine
import Foundation

final class AppRouter: ObservableObject {

    enum Tab: Int, CaseIterable {
        case today = 0
        case focus = 1
        case places = 2
        case pet = 3
        case me = 4
    }

    @Published var tab: Tab = .today

    init() {
        // 调试/截图用：启动参数带 -startTab pet 就从伙伴页打开。
        // CI 里 simctl 没法模拟点击，只能靠这个截到指定页面。
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-startTab"),
              arguments.indices.contains(index + 1) else { return }

        switch arguments[index + 1] {
        case "focus": tab = .focus
        case "places": tab = .places
        case "pet": tab = .pet
        case "me": tab = .me
        default: tab = .today
        }
    }
}
