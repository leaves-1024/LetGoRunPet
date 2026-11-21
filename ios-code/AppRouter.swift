//
//  AppRouter.swift
//  LetGoRunPet
//
//  全局路由：Tab 选中项 + 轻量跳转。
//  目前只用来支持「我的页点宠物小卡 → 跳到伙伴页」，
//  后面如果要做深链（通知点进来直达某个页面）也放这里。
//

import Combine

final class AppRouter: ObservableObject {

    enum Tab: Int, CaseIterable {
        case today = 0
        case focus = 1
        case places = 2
        case pet = 3
        case me = 4
    }

    @Published var tab: Tab = .today
}
