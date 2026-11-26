//
//  LetGoRunPetApp.swift
//  LetGoRunPet
//

import SwiftUI
import UserNotifications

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
        // 命令行自检：`-ocrSelfTest` / `-noiseSelfTest` / `-notifSelfTest`
        // 见 DebugSelfTest.swift，结果用 `xcrun simctl launch --console-pty` 看。
        DebugSelfTest.runIfRequested()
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
            .onAppear {
                // 通知权限：第一次启动就问一次（系统只会问一次）。
                // CI / 截图 / 自检带启动参数时不弹，否则权限框会挡在截图上。
                if !Self.isAutomationLaunch {
                    LocalNotifier.shared.requestAuthorization()
                }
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

    /// 自动化启动（CI 截图、录屏、自检）时不要弹系统权限框。
    static var isAutomationLaunch: Bool {
        ProcessInfo.processInfo.arguments.contains { argument in
            argument == "-autoTour"
                || argument == "-exportFullPage"
                || argument == "-ocrSelfTest"
                || argument == "-noiseSelfTest"
                || argument == "-notifSelfTest"
                || argument.hasPrefix("-startTab")
                || argument.hasPrefix("-force")
                || argument.hasPrefix("-seed")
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


// MARK: - 本地通知

/// 提醒（每日一次）與專注完成通知。
/// 放在這支檔案裡是為了避免新增檔案還要改 project.pbxproj。
final class LocalNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = LocalNotifier()

    private let center = UNUserNotificationCenter.current()
    private static let reminderID = "letgorunpet.daily-reminder"
    private static let focusID = "letgorunpet.focus-finished"

    private override init() {
        super.init()
        center.delegate = self
    }

    func requestAuthorization(_ completion: ((Bool) -> Void)? = nil) {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async { completion?(granted) }
        }
    }

    /// 每天固定時間提醒；重複呼叫會覆蓋舊的。
    func scheduleDailyReminder(hour: Int, minute: Int, completion: ((Error?) -> Void)? = nil) {
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        guard hour >= 0, hour < 24, minute >= 0, minute < 60 else { return }

        let content = UNMutableNotificationContent()
        content.title = L10n.string("該專注一下了")
        content.body = L10n.string("回來陪夥伴專注 25 分鐘吧")
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        center.add(UNNotificationRequest(identifier: Self.reminderID,
                                         content: content,
                                         trigger: trigger)) { error in
            // 没授权时 add 会报错，但以前是静默丢掉；留个回调给自检和排查用。
            DispatchQueue.main.async { completion?(error) }
        }
    }

    func cancelDailyReminder() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
    }

    /// 專注結束立刻跳一張通知（App 在前景時也顯示）。
    func notifyFocusFinished(minutes: Int) {
        let content = UNMutableNotificationContent()
        content.title = L10n.string("專注完成")
        content.body = L10n.format("完成了 %lld 分鐘，休息一下吧", minutes)
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.focusID,
                                         content: content,
                                         trigger: trigger))
    }

    // App 在前景時也讓通知顯示出來
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                               willPresent notification: UNNotification,
                               withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
