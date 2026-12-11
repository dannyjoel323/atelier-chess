import AVFoundation
import Foundation

@MainActor
public final class SoundPlayer {
    public static let shared = SoundPlayer()
    public var isMuted = false

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let sampleRate: Double = 44100
    private let format: AVAudioFormat

    private var moveBuffer: AVAudioPCMBuffer?
    private var captureBuffer: AVAudioPCMBuffer?
    private var checkBuffer: AVAudioPCMBuffer?

    private init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)

        moveBuffer = makeWoodTapBuffer(baseFreq: 165, duration: 0.085, snap: 0.28, amp: 0.42)
        captureBuffer = makeWoodTapBuffer(baseFreq: 235, duration: 0.105, snap: 0.55, amp: 0.52)
        checkBuffer = makeChimeBuffer(freq: 520, duration: 0.19, amp: 0.22)
    }

    private func ensureRunning() -> Bool {
        if isMuted { return false }
        if !engine.isRunning {
            try? engine.start()
        }
        if !playerNode.isPlaying {
            playerNode.play()
        }
        return engine.isRunning
    }

    public func playMove() {
        guard ensureRunning(), let buf = moveBuffer else { return }
        playerNode.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
    }

    public func playCapture() {
        guard ensureRunning(), let buf = captureBuffer else { return }
        playerNode.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
    }

    public func playCastle() {
        playMove()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
            self?.playMove()
        }
    }

    public func playCheck() {
        guard ensureRunning(), let buf = checkBuffer else { return }
        playerNode.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
    }

    private func makeWoodTapBuffer(baseFreq: Double, duration: Double, snap: Double, amp: Double) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(sampleRate * duration)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return nil }
        buf.frameLength = count
        guard let data = buf.floatChannelData?[0] else { return nil }

        for i in 0..<Int(count) {
            let t = Double(i) / sampleRate
            let envBody = exp(-t * 48.0)
            let envClick = exp(-t * 210.0)
            let body = sin(2.0 * .pi * (baseFreq * exp(-t * 8.0)) * t) * envBody
            let overtone = sin(2.0 * .pi * (baseFreq * 2.45) * t) * envClick * snap
            let noise = Double.random(in: -1...1) * envClick * 0.25 * snap
            data[i] = Float((body + overtone + noise) * amp)
        }
        return buf
    }

    private func makeChimeBuffer(freq: Double, duration: Double, amp: Double) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(sampleRate * duration)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return nil }
        buf.frameLength = count
        guard let data = buf.floatChannelData?[0] else { return nil }

        for i in 0..<Int(count) {
            let t = Double(i) / sampleRate
            let env = exp(-t * 16.0) * min(1.0, t / 0.008)
            let s = sin(2.0 * .pi * freq * t) * 0.7 + sin(2.0 * .pi * freq * 1.5 * t) * 0.3
            data[i] = Float(s * env * amp)
        }
        return buf
    }
}
