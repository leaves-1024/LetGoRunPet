//
//  DebugSelfTest.swift
//  LetGoRunPet
//
//  `-ocrSelfTest` / `-noiseSelfTest` / `-notifSelfTest`：
//  在没有手指可点的环境（CI、agent、命令行）里，把「文字识别 / 白噪音 / 本地通知」
//  三条链路真的跑一遍，把结果打到 stdout（配 `xcrun simctl launch --console-pty` 看）。
//
//  只在 Debug 生效，Release 里整个文件是空的。
//

#if DEBUG

import UIKit
import UserNotifications

enum DebugSelfTest {

    static func runIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-ocrSelfTest") { runOCR() }
        if args.contains("-noiseSelfTest") { runNoise() }
        if args.contains("-notifSelfTest") { runNotifications() }
    }

    // MARK: 文字识别

    private static func runOCR() {
        let image = renderedTextImage("错题本 LetGoRunPet OCR 2026")
        MistakeOCR.recognize(image) { result in
            print("SELFTEST-OCR lines=\(result.lines.count)")
            print("SELFTEST-OCR title=\(result.titleCandidate)")
            print("SELFTEST-OCR text=\(result.text.replacingOccurrences(of: "\n", with: " | "))")
        }
    }

    /// 现场画一张带字的图，不依赖相册、也不依赖真机相机。
    private static func renderedTextImage(_ text: String) -> UIImage {
        let size = CGSize(width: 900, height: 320)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 64, weight: .semibold),
                .foregroundColor: UIColor.black
            ]
            (text as NSString).draw(at: CGPoint(x: 40, y: 110), withAttributes: attributes)
        }
    }

    // MARK: 白噪音

    private static func runNoise() {
        let player = WhiteNoisePlayer()

        // 先叠两层（雨 + 海浪），验证多路混音
        player.toggle(.rain)
        player.toggle(.waves)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            print("SELFTEST-NOISE multi \(player.debugReport)")

            // 再关掉一层，剩一层继续播
            player.toggle(.waves)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                print("SELFTEST-NOISE single \(player.debugReport)")

                player.stop()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    print("SELFTEST-NOISE after-stop isPlaying=\(player.isPlaying) engine=\(player.debugEngineRunning)")
                }
            }
        }
    }

    // MARK: 本地通知

    private static func runNotifications() {
        let notifier = LocalNotifier.shared
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            print("SELFTEST-NOTIF authorization=\(settings.authorizationStatus.rawValue) alertSetting=\(settings.alertSetting.rawValue)")
        }
        notifier.scheduleDailyReminder(hour: 21, minute: 30) { error in
            print("SELFTEST-NOTIF add-error=\(error.map { "\($0)" } ?? "none")")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                for request in requests {
                    print("SELFTEST-NOTIF pending id=\(request.identifier) trigger=\(String(describing: request.trigger)) title=\(request.content.title)")
                }
                print("SELFTEST-NOTIF pending-count=\(requests.count)")
                notifier.cancelDailyReminder()
            }
        }
    }
}

#endif
