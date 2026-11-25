//
//  WhiteNoisePlayer.swift
//  LetGoRunPet
//
//  Self-contained focus ambience. No bundled audio asset.
//

import AVFoundation
import Combine

final class WhiteNoisePlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    /// 播放失敗時給 UI 看的訊息（不要靜默吞掉，否則使用者只看到按鈕沒反應）。
    @Published private(set) var lastError: String?

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var buffer: AVAudioPCMBuffer?
    private var didConnect = false
    private var interruptionObserver: NSObjectProtocol?

    func toggle() {
        isPlaying ? stop() : start()
    }

    func start() {
        guard !isPlaying else { return }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100,
                                             channels: 1) else {
                lastError = L10n.string("無法建立音訊格式")
                return
            }

            if !didConnect {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                didConnect = true
            }

            if buffer == nil {
                buffer = makeNoiseBuffer(format: format)
            }
            guard let buffer else {
                lastError = L10n.string("無法產生白噪音緩衝")
                return
            }

            engine.prepare()
            if !engine.isRunning {
                try engine.start()
            }

            observeInterruption()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
            isPlaying = true
            lastError = nil
        } catch {
            isPlaying = false
            lastError = L10n.format("白噪音播放失敗：%@", "\(error.localizedDescription)")
            // 已經把 session 設成 active 才失敗時，要還原，否則會擋住其他 App 的播放。
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func stop() {
        player.stop()
        if engine.isRunning {
            engine.stop()
        }
        isPlaying = false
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
            self.stop()
        }
    }

    private func makeNoiseBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(44_100 * 2)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }

        buffer.frameLength = frames
        var smoothed: Float = 0
        for index in 0..<Int(frames) {
            // Slight low-pass smoothing: less hiss than pure white noise.
            let white = Float.random(in: -1...1)
            smoothed = smoothed * 0.35 + white * 0.65
            channel[index] = smoothed * 0.075
        }
        return buffer
    }

    deinit {
        if let interruptionObserver = interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        if didConnect {
            player.stop()
            engine.stop()
        }
    }
}
