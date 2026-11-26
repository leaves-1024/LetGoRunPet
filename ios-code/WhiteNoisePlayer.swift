//
//  WhiteNoisePlayer.swift
//  LetGoRunPet
//
//  专注时的环境音。
//
//  音源是打包在 App 里的真实录音（Resources/Sounds/*.m4a，每个 20 秒、AAC 96k 单声道），
//  不再在代码里合成。每种音色一个 AVAudioPlayer 循环播放，可以几层一起叠。
//

import AVFoundation
import Combine

// MARK: - 音色

enum WhiteNoiseKind: String, CaseIterable, Identifiable {
    case white
    case rain
    case waves
    case forest
    case stream
    case wind

    var id: String { rawValue }

    var title: String {
        switch self {
        case .white:  return L10n.string("白噪音")
        case .rain:   return L10n.string("雨聲")
        case .waves:  return L10n.string("海浪")
        case .forest: return L10n.string("森林")
        case .stream: return L10n.string("溪流")
        case .wind:   return L10n.string("風聲")
        }
    }

    var symbolName: String {
        switch self {
        case .white:  return "waveform"
        case .rain:   return "cloud.rain.fill"
        case .waves:  return "water.waves"
        case .forest: return "leaf.fill"
        case .stream: return "drop.fill"
        case .wind:   return "wind"
        }
    }

    /// 打包在 `Resources/Sounds/` 里的文件名。
    var fileName: String { rawValue }
}

// MARK: - 播放器

final class WhiteNoisePlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    /// 正在同时播的音色。白噪音、雨声、海浪……可以叠着一起播。
    @Published private(set) var activeKinds: Set<WhiteNoiseKind> = []
    /// 播放失敗時給 UI 看的訊息（不要靜默吞掉，否則使用者只看到按鈕沒反應）。
    @Published private(set) var lastError: String?

    /// 音量（0…1），會被記住。多層一起播時是總音量。
    @Published private(set) var volume: Float = 0.8
    /// 睡眠定時：nil = 不自動停止。
    @Published private(set) var sleepTimerMinutes: Int?

    private static let volumeDefaultsKey = "whiteNoiseVolume"
    private static let fadeInterval: TimeInterval = 0.05
    private static let fadeDuration: TimeInterval = 1.2

    private var players: [WhiteNoiseKind: AVAudioPlayer] = [:]
    /// 0…1 的淡入淡出係數，跟 volume 分開放，否則淡出會把用戶設的音量蓋掉。
    private var fadeLevel: Float = 0
    private var fadeTimer: Timer?
    private var sleepTimer: Timer?
    private var isFadingOut = false
    private var interruptionObserver: NSObjectProtocol?

    init() {
        if let savedVolume = UserDefaults.standard.object(forKey: Self.volumeDefaultsKey) as? Double {
            volume = Float(min(1, max(0, savedVolume)))
        }
        observeInterruption()
    }

    // MARK: - 查詢

    func isActive(_ kind: WhiteNoiseKind) -> Bool {
        activeKinds.contains(kind)
    }

    var activeTitles: [String] {
        WhiteNoiseKind.allCases.filter { activeKinds.contains($0) }.map { $0.title }
    }

    // MARK: - 音量 / 定時

    func setVolume(_ value: Float) {
        volume = min(1, max(0, value))
        UserDefaults.standard.set(Double(volume), forKey: Self.volumeDefaultsKey)
        if fadeTimer == nil {
            applyGains()
        }
    }

    /// nil = 取消定時。
    func setSleepTimer(_ minutes: Int?) {
        sleepTimer?.invalidate()
        sleepTimer = nil

        guard let minutes else {
            sleepTimerMinutes = nil
            return
        }

        sleepTimerMinutes = minutes
        sleepTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes) * 60,
                                          repeats: false) { [weak self] _ in
            guard let self else { return }
            self.sleepTimerMinutes = nil
            self.stop()
        }
    }

    var sleepTimerLabel: String {
        guard let minutes = sleepTimerMinutes else { return L10n.string("不自動停止") }
        return L10n.format("%lld 分鐘後停止", minutes)
    }

    // MARK: - 播放

    /// 点一下「播 / 不播」这一层。
    func toggle(_ kind: WhiteNoiseKind) {
        isActive(kind) ? remove(kind) : add(kind)
    }

    /// 没在播就开一层白噪音（自检和旧调用方用）。
    func start() {
        if activeKinds.isEmpty { add(.white) }
    }

    func stop() {
        guard isPlaying else { return }
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerMinutes = nil
        fadeOutAll()
    }

    private func add(_ kind: WhiteNoiseKind) {
        guard let player = player(for: kind) else {
            lastError = L10n.string("無法讀取音訊檔")
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            lastError = L10n.format("白噪音播放失敗：%@", "\(error.localizedDescription)")
            return
        }

        player.currentTime = 0
        player.volume = 0
        player.play()

        activeKinds.insert(kind)
        isPlaying = true
        lastError = nil
        fadeIn()
    }

    /// 关掉其中一层：先 0.2 秒淡出再停，避免「啪」一声。
    private func remove(_ kind: WhiteNoiseKind) {
        guard let player = players[kind] else {
            activeKinds.remove(kind)
            return
        }
        activeKinds.remove(kind)

        let base = player.volume
        for step in 1...4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05 * Double(step)) {
                player.volume = base * Float(4 - step) / 4
                if step == 4 { player.stop() }
            }
        }

        if activeKinds.isEmpty {
            fadeOutAll()
        } else {
            applyGains()
        }
    }

    private func player(for kind: WhiteNoiseKind) -> AVAudioPlayer? {
        if let existing = players[kind] { return existing }
        guard let url = Self.url(for: kind) else { return nil }
        guard let created = try? AVAudioPlayer(contentsOf: url) else { return nil }
        created.numberOfLoops = -1
        created.prepareToPlay()
        players[kind] = created
        return created
    }

    static func url(for kind: WhiteNoiseKind) -> URL? {
        Bundle.main.url(forResource: kind.fileName, withExtension: "m4a", subdirectory: "Sounds")
            ?? Bundle.main.url(forResource: kind.fileName, withExtension: "m4a")
    }

    /// 每多叠一层，单层就压一点，避免几层加起来爆掉。
    /// 用 1/√n：两层各 0.71，六层各 0.41，听起来总响度差不多。
    private func applyGains() {
        let count = max(1, activeKinds.count)
        let layerGain = 1 / sqrtf(Float(count))
        for (kind, player) in players where activeKinds.contains(kind) {
            player.volume = volume * fadeLevel * layerGain
        }
    }

    private func fadeIn() {
        fadeTimer?.invalidate()
        fadeLevel = 0
        applyGains()

        let steps = max(1, Int(Self.fadeDuration / Self.fadeInterval))
        var step = 0
        fadeTimer = Timer.scheduledTimer(withTimeInterval: Self.fadeInterval, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            step += 1
            self.fadeLevel = Float(min(1, Double(step) / Double(steps)))
            self.applyGains()
            if step >= steps {
                timer.invalidate()
                self.fadeTimer = nil
                self.fadeLevel = 1
                self.applyGains()
            }
        }
    }

    private func fadeOutAll() {
        guard isPlaying, !isFadingOut else {
            stopImmediately()
            return
        }
        isFadingOut = true
        fadeTimer?.invalidate()

        let start = fadeLevel
        let steps = max(1, Int((Self.fadeDuration * 0.8) / Self.fadeInterval))
        var step = 0
        fadeTimer = Timer.scheduledTimer(withTimeInterval: Self.fadeInterval, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            step += 1
            self.fadeLevel = start * (1 - Float(min(1, Double(step) / Double(steps))))
            self.applyGains()
            if step >= steps {
                timer.invalidate()
                self.fadeTimer = nil
                self.isFadingOut = false
                self.stopImmediately()
            }
        }
    }

    private func stopImmediately() {
        fadeTimer?.invalidate()
        fadeTimer = nil
        isFadingOut = false
        fadeLevel = 0
        for player in players.values { player.stop() }
        isPlaying = false
        activeKinds.removeAll()
        try? AVAudioSession.sharedInstance().setActive(false,
                                                      options: .notifyOthersOnDeactivation)
    }

    /// 來電 / 其他 App 搶佔音訊時，把狀態同步成「已停止」，
    /// 否則 UI 會顯示播放中但其實沒聲音。
    private func observeInterruption() {
        guard interruptionObserver == nil else { return }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            self.stopImmediately()
        }
    }

    deinit {
        fadeTimer?.invalidate()
        sleepTimer?.invalidate()
        if let interruptionObserver = interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        for player in players.values { player.stop() }
    }

    #if DEBUG
    /// `-noiseSelfTest` 用：把「檔案有沒有載到、有沒有真的在播」一次讲清楚。
    /// 听感要人耳判断；这里只能证明音檔存在、时长对、volume 不是 0。
    var debugPlayerCount: Int { players.count }

    var debugReport: String {
        let loaded = players
            .map { "\($0.key.rawValue):\(String(format: "%.2f", $0.value.volume))" }
            .sorted()
            .joined(separator: ",")
        let durations = players
            .map { "\($0.key.rawValue)=\(String(format: "%.1f", $0.value.duration))s" }
            .sorted()
            .joined(separator: ",")
        let playing = players.filter { $0.value.isPlaying }.keys.map { $0.rawValue }.sorted().joined(separator: "+")
        return "isPlaying=\(isPlaying) layers=[\(playing)] volumes=[\(loaded)] "
            + "files=[\(durations)] fade=\(String(format: "%.2f", fadeLevel)) "
            + "session=\(AVAudioSession.sharedInstance().category.rawValue) "
            + "error=\(lastError ?? "none")"
    }
    #endif
}
