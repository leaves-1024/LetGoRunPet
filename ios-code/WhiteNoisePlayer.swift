//
//  WhiteNoisePlayer.swift
//  LetGoRunPet
//
//  Self-contained focus ambience. No bundled audio asset: every sound is
//  synthesised in code, looped seamlessly and cached per kind.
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

    private var fadeTimer: Timer?
    private var sleepTimer: Timer?
    private var isFadingOut = false

    private let engine = AVAudioEngine()
    private let format: AVAudioFormat?
    /// 一种音色一个播放节点，各自循环，混音器把它们叠起来。
    private var nodes: [WhiteNoiseKind: AVAudioPlayerNode] = [:]
    private var interruptionObserver: NSObjectProtocol?

    /// 每種音色只合成一次，切回來不用重算（合成一次約 8 秒樣本）。
    private var bufferCache: [WhiteNoiseKind: AVAudioPCMBuffer] = [:]

    init() {
        format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
        if let savedVolume = UserDefaults.standard.object(forKey: Self.volumeDefaultsKey) as? Double {
            volume = Float(min(1, max(0, savedVolume)))
        }
        engine.mainMixerNode.outputVolume = volume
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
        let clamped = min(1, max(0, value))
        volume = clamped
        UserDefaults.standard.set(Double(clamped), forKey: Self.volumeDefaultsKey)
        if fadeTimer == nil && !isFadingOut {
            engine.mainMixerNode.outputVolume = clamped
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
        let timer = Timer.scheduledTimer(withTimeInterval: Double(minutes) * 60,
                                         repeats: false) { [weak self] _ in
            guard let self else { return }
            self.sleepTimerMinutes = nil
            self.stop()
        }
        sleepTimer = timer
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

    func stopAll() {
        stop()
    }

    private func add(_ kind: WhiteNoiseKind) {
        guard let format else {
            lastError = L10n.string("無法建立音訊格式")
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let node: AVAudioPlayerNode
            if let existing = nodes[kind] {
                node = existing
            } else {
                let created = AVAudioPlayerNode()
                engine.attach(created)
                engine.connect(created, to: engine.mainMixerNode, format: format)
                nodes[kind] = created
                node = created
            }

            let buffer: AVAudioPCMBuffer?
            if let cached = bufferCache[kind] {
                buffer = cached
            } else {
                buffer = makeBuffer(kind: kind, format: format)
                bufferCache[kind] = buffer
            }
            guard let buffer else {
                lastError = L10n.string("無法產生音訊緩衝")
                return
            }

            engine.prepare()
            if !engine.isRunning {
                try engine.start()
            }

            observeInterruption()
            node.scheduleBuffer(buffer, at: nil, options: .loops)
            node.volume = 1
            node.play()

            activeKinds.insert(kind)
            applyLayerGain()
            isPlaying = true
            lastError = nil
            fade(to: volume)
        } catch {
            lastError = L10n.format("白噪音播放失敗：%@", "\(error.localizedDescription)")
            // 已經把 session 設成 active 才失敗時，要還原，否則會擋住其他 App 的播放。
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// 关掉其中一层：先 0.2 秒淡出再停，避免「啪」一声。
    private func remove(_ kind: WhiteNoiseKind) {
        guard let node = nodes[kind] else {
            activeKinds.remove(kind)
            return
        }
        activeKinds.remove(kind)
        applyLayerGain()
        let base = node.volume
        for step in 1...4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05 * Double(step)) {
                node.volume = base * Float(4 - step) / 4
                if step == 4 { node.stop() }
            }
        }
        if activeKinds.isEmpty {
            // 最后一层关掉了：把引擎和 session 一起收掉。
            fadeOutAll()
        }
    }

    /// 每多叠一层，单层就压一点，避免几层加起来爆掉（削波会变刺耳）。
    /// 用 1/√n：两层各 0.71，六层各 0.41，听起来总响度差不多。
    private func applyLayerGain() {
        let gain = 1 / sqrtf(Float(max(1, activeKinds.count)))
        for (kind, node) in nodes where activeKinds.contains(kind) {
            node.volume = gain
        }
    }

    private func fade(to target: Float) {
        fadeTimer?.invalidate()
        engine.mainMixerNode.outputVolume = 0
        let steps = max(1, Int(Self.fadeDuration / Self.fadeInterval))
        var step = 0
        fadeTimer = Timer.scheduledTimer(withTimeInterval: Self.fadeInterval, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            step += 1
            let progress = Float(min(1, Double(step) / Double(steps)))
            self.engine.mainMixerNode.outputVolume = target * progress
            if step >= steps {
                timer.invalidate()
                self.fadeTimer = nil
                self.engine.mainMixerNode.outputVolume = target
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
        let start = engine.mainMixerNode.outputVolume
        let steps = max(1, Int((Self.fadeDuration * 0.8) / Self.fadeInterval))
        var step = 0
        fadeTimer = Timer.scheduledTimer(withTimeInterval: Self.fadeInterval, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            step += 1
            let progress = Float(min(1, Double(step) / Double(steps)))
            self.engine.mainMixerNode.outputVolume = start * (1 - progress)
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
        for node in nodes.values { node.stop() }
        if engine.isRunning {
            engine.stop()
        }
        engine.mainMixerNode.outputVolume = volume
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

    // MARK: - 合成

    private func makeBuffer(kind: WhiteNoiseKind, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let samples = seamlessLoop(makeSamples(kind: kind), fadeSamples: 6_615) // 0.15 s
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }

        buffer.frameLength = AVAudioFrameCount(samples.count)
        for index in 0..<samples.count {
            channel[index] = samples[index]
        }
        return buffer
    }

    /// 8 秒、44.1 kHz 單聲道；所有低頻調變的頻率都取 1/8 Hz 的整數倍，接縫才不會有斷點。
    private func makeSamples(kind: WhiteNoiseKind) -> [Float] {
        let sampleRate: Double = 44_100
        let seconds: Double = 8
        let count = Int(sampleRate * seconds)
        var out = [Float](repeating: 0, count: count)

        switch kind {
        case .white:
            var smoothed: Float = 0
            for index in 0..<count {
                let white = Float.random(in: -1...1)
                smoothed = smoothed * 0.35 + white * 0.65
                out[index] = smoothed * 0.075
            }

        case .rain:
            // 偏亮的高頻底噪 + 隨機雨滴
            var smoothed: Float = 0
            for index in 0..<count {
                let white = Float.random(in: -1...1)
                smoothed = smoothed * 0.2 + white * 0.8
                out[index] = smoothed * 0.045
            }
            addDroplets(&out, sampleRate: sampleRate, perSecond: 70, gain: 0.10, tone: 1_200...3_200)

        case .waves:
            // 棕色噪聲 + 8 秒一個浪的包絡（剛好整數週期，接縫平滑）
            var brown: Float = 0
            for index in 0..<count {
                let white = Float.random(in: -1...1)
                brown = (brown + white * 0.02) * 0.995
                let time = Double(index) / sampleRate
                let swell = 0.30 + 0.70 * Float(pow(max(0, sin(2 * .pi * time / seconds)), 1.7))
                out[index] = brown * 1.6 * swell
            }

        case .forest:
            // 低頻風聲鋪底 + 鳥叫
            var smoothed: Float = 0
            for index in 0..<count {
                let white = Float.random(in: -1...1)
                smoothed = smoothed * 0.08 + white * 0.02
                let time = Double(index) / sampleRate
                let shimmer = 0.85 + 0.15 * Float(sin(2 * .pi * 3 * time / seconds))
                out[index] = smoothed * 2.2 * shimmer
            }
            addChirps(&out, sampleRate: sampleRate, perLoop: 5)

        case .stream:
            // 中頻噪聲 + 快速起伏 + 水泡
            var smoothed: Float = 0
            for index in 0..<count {
                let white = Float.random(in: -1...1)
                smoothed = smoothed * 0.55 + white * 0.45
                let time = Double(index) / sampleRate
                let ripple = 0.85 + 0.15 * Float(sin(2 * .pi * 24 * time / seconds))
                out[index] = smoothed * 0.06 * ripple
            }
            addDroplets(&out, sampleRate: sampleRate, perSecond: 22, gain: 0.06, tone: 700...1_800)

        case .wind:
            // 低通噪聲 + 兩個慢速 LFO
            var smoothed: Float = 0
            for index in 0..<count {
                let white = Float.random(in: -1...1)
                smoothed = smoothed * 0.05 + white * 0.012
                let time = Double(index) / sampleRate
                let lfo1 = Float(sin(2 * .pi * 1 * time / seconds))
                let lfo2 = Float(sin(2 * .pi * 3 * time / seconds + 1.1))
                let gust = 0.55 + 0.30 * lfo1 + 0.15 * lfo2
                out[index] = smoothed * 3.4 * max(0.05, gust)
            }
        }

        // 防止相加後爆音
        for index in 0..<count {
            out[index] = max(-0.9, min(0.9, out[index]))
        }
        return out
    }

    /// 隨機的短促「滴」聲（雨滴、水泡共用）。超出尾端的部分繞回開頭，接縫才不會斷。
    private func addDroplets(_ out: inout [Float],
                             sampleRate: Double,
                             perSecond: Int,
                             gain: Float,
                             tone: ClosedRange<Float>) {
        let count = out.count
        let seconds = Double(count) / sampleRate
        let total = max(1, Int(seconds) * perSecond)

        for _ in 0..<total {
            let start = Int.random(in: 0..<count)
            let length = Int.random(in: 120...420)
            let level = Float.random(in: (gain * 0.3)...gain)
            let frequency = Float.random(in: tone)
            let step = 2 * Float.pi * frequency / Float(sampleRate)
            var phase: Float = 0

            for offset in 0..<length {
                let envelope = expf(-Float(offset) / (Float(length) * 0.32))
                phase += step
                out[(start + offset) % count] += sinf(phase) * envelope * level
            }
        }
    }

    /// 鳥叫：短促、頻率微微上揚的哨音。
    private func addChirps(_ out: inout [Float], sampleRate: Double, perLoop: Int) {
        let count = out.count

        for _ in 0..<max(1, perLoop) {
            let start = Int.random(in: 0..<count)
            let length = Int.random(in: 2_600...6_000)
            let base = Float.random(in: 2_200...3_600)
            let level = Float.random(in: 0.02...0.05)
            var phase: Float = 0

            for offset in 0..<length {
                let progress = Float(offset) / Float(length)
                let envelope = sinf(Float.pi * progress) * (1 - progress * 0.5)
                let frequency = base * (1 + 0.30 * sinf(6 * Float.pi * progress))
                phase += 2 * Float.pi * frequency / Float(sampleRate)
                out[(start + offset) % count] += sinf(phase) * envelope * level
            }
        }
    }

    /// 把尾巴的 fade 段交叉淡入開頭，然後剪掉尾巴 → 循環播放聽不出接縫。
    private func seamlessLoop(_ samples: [Float], fadeSamples: Int) -> [Float] {
        guard samples.count > fadeSamples * 2, fadeSamples > 0 else { return samples }
        var out = samples
        let count = samples.count

        for index in 0..<fadeSamples {
            let weight = Float(index) / Float(fadeSamples)
            out[index] = samples[index] * weight + samples[count - fadeSamples + index] * (1 - weight)
        }
        return Array(out[0..<(count - fadeSamples)])
    }

    deinit {
        fadeTimer?.invalidate()
        sleepTimer?.invalidate()
        if let interruptionObserver = interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        for node in nodes.values { node.stop() }
        if engine.isRunning { engine.stop() }
    }

    #if DEBUG
    /// `-noiseSelfTest` 用：把「引擎跑没跑、有没有真的排上非静音样本」一次讲清楚。
    /// 听感要人耳判断；这里只能证明信号链是通的、缓冲不是静音。
    var debugEngineRunning: Bool { engine.isRunning }

    var debugReport: String {
        var frames = 0
        var rms: Float = 0
        var peak: Float = 0
        if let buffer = activeKinds.compactMap({ bufferCache[$0] }).first,
           let channel = buffer.floatChannelData?[0] {
            frames = Int(buffer.frameLength)
            var sum: Float = 0
            for index in 0..<frames {
                let value = channel[index]
                sum += value * value
                peak = max(peak, abs(value))
            }
            rms = frames > 0 ? sqrtf(sum / Float(frames)) : 0
        }
        let layers = activeKinds.map { $0.rawValue }.sorted().joined(separator: "+")
        let gains = nodes
            .filter { activeKinds.contains($0.key) }
            .map { "\($0.key.rawValue)=\(String(format: "%.2f", $0.value.volume))" }
            .sorted()
            .joined(separator: ",")
        let mixer = String(format: "%.2f", engine.mainMixerNode.outputVolume)
        return "isPlaying=\(isPlaying) engine=\(engine.isRunning) nodes=\(nodes.count) "
            + "layers=[\(layers)] gains=[\(gains)] mixer=\(mixer) frames=\(frames) "
            + "rms=\(String(format: "%.4f", rms)) peak=\(String(format: "%.3f", peak)) "
            + "peak-dBFS=\(String(format: "%.1f", 20 * log10(max(peak, 0.000001)))) "
            + "volume=\(String(format: "%.2f", volume)) "
            + "session=\(AVAudioSession.sharedInstance().category.rawValue) "
            + "error=\(lastError ?? "none")"
    }
    #endif
}
