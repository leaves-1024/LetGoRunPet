//
//  PageSnapshot.swift
//  LetGoRunPet
//
//  整页导出（仅 Debug）。
//  模拟器没法滚动，CI 截图永远只有首屏；启动参数带上 -exportFullPage 时，
//  各页把自己的整页内容交给这里渲染成一张长图，写进 Documents/fullpage.png，
//  CI 再把它从 App 容器里拉出来，就能一次看完整页。
//

#if DEBUG
import SwiftUI
import UIKit

@MainActor
enum PageSnapshot {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-exportFullPage")
    }

    /// - Parameters:
    ///   - content: 整页内容。**不要传 ScrollView**，直接传它里面的 VStack，
    ///     否则高度会被滚窗约束成一屏。环境对象由调用方先 `.environmentObject(...)` 补上。
    ///   - delay: 等数据与布局稳定后再渲染，避免截到空状态
    static func exportIfRequested<Content: View>(_ content: Content,
                                                 after delay: TimeInterval = 1.5) {
        guard isRequested else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let renderer = ImageRenderer(content: content
                .frame(width: UIScreen.main.bounds.width)
                .environment(\.colorScheme, .light))
            renderer.scale = 2

            guard let image = renderer.uiImage, let data = image.pngData() else { return }

            let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("fullpage.png")
            try? data.write(to: url)
        }
    }
}

// MARK: - 自动巡览（仅 Debug）

/// 启动参数 `-autoTour`：每 3.5 秒换一个页面 / 一套皮肤，并把当前进度写进
/// Documents/tour.txt（`序号|名字`）。CI 轮询这个文件来同步截图，
/// 一次运行就能把 5 个 Tab + 4 套皮肤全拍下来，不用为每张图跑一遍构建。
@MainActor
final class DebugTour {
    static let shared = DebugTour()

    private struct Step {
        let tab: AppRouter.Tab
        let label: String
        let skin: String?
    }

    private let steps: [Step] = [
        Step(tab: .today, label: "today", skin: nil),
        Step(tab: .focus, label: "focus", skin: nil),
        Step(tab: .places, label: "places", skin: nil),
        Step(tab: .pet, label: "pet-cat", skin: "cat"),
        Step(tab: .pet, label: "pet-official", skin: "official"),
        Step(tab: .pet, label: "pet-blonde", skin: "blonde"),
        Step(tab: .pet, label: "pet-frieren", skin: "frieren"),
        Step(tab: .me, label: "me", skin: nil)
    ]

    private var task: Task<Void, Never>?

    func startIfRequested(router: AppRouter) {
        guard task == nil,
              ProcessInfo.processInfo.arguments.contains("-autoTour") else { return }

        task = Task { @MainActor in
            // 先等首页数据和入场动画稳定
            try? await Task.sleep(nanoseconds: 2_500_000_000)

            for (index, step) in steps.enumerated() {
                if let skin = step.skin {
                    UserDefaults.standard.set(skin, forKey: "selectedSkinID")
                }
                router.tab = step.tab
                write(index: index + 1, label: step.label)
                // 停留 5.5 秒：CI 那边每张图要截图 + 轮询，间隔太短会漏拍
                try? await Task.sleep(nanoseconds: 5_500_000_000)
            }
        }
    }

    private func write(index: Int, label: String) {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = dir.appendingPathComponent("tour.txt")
        try? "\(index)|\(label)".write(to: url, atomically: true, encoding: .utf8)
    }
}
#endif
