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

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var buffer: AVAudioPCMBuffer?
    private var didConnect = false

    func toggle() {
        isPlaying ? stop() : start()
    }

    func start() {
        guard !isPlaying else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100,
                                             channels: 1) else { return }

            if !didConnect {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                didConnect = true
            }

            if buffer == nil {
                buffer = makeNoiseBuffer(format: format)
            }
            guard let buffer else { return }

            engine.prepare()
            if !engine.isRunning {
                try engine.start()
            }

            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
            isPlaying = true
        } catch {
            isPlaying = false
        }
    }

    func stop() {
        player.stop()
        if engine.isRunning {
            engine.pause()
        }
        isPlaying = false
        try? AVAudioSession.sharedInstance().setActive(false,
                                                      options: .notifyOthersOnDeactivation)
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
        player.stop()
        engine.stop()
    }
}
