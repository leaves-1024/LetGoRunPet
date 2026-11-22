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
#endif
