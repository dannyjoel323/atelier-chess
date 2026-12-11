import AVFoundation
import Foundation

/// Tiny synthesized Y2K sound kit: glassy blips, laser zaps, arpeggios and fanfares.
@MainActor
public final class SoundPlayer {
    public static let shared = SoundPlayer()
    public var isMuted = false

    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = []
    private var nextNode = 0
    private let sampleRate: Double = 44100
    private let format: AVAudioFormat
    private var cache: [String: AVAudioPCMBuffer] = [:]

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        for _ in 0..<4 {
            let n = AVAudioPlayerNode()
            engine.attach(n)
            engine.connect(n, to: engine.mainMixerNode, format: format)
            nodes.append(n)
        }
        engine.mainMixerNode.outputVolume = 0.8
    }

    private func play(_ key: String, _ make: () -> AVAudioPCMBuffer?) {
        guard !isMuted else { return }
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { return }
        let buf: AVAudioPCMBuffer
        if let b = cache[key] { buf = b } else {
            guard let b = make() else { return }
            cache[key] = b
            buf = b
        }
        let node = nodes[nextNode]
        nextNode = (nextNode + 1) % nodes.count
        if !node.isPlaying { node.play() }
        node.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
    }

    // MARK: - Public sounds

    public func playMove() { play("move") { blip(from: 880, to: 520, duration: 0.07, amp: 0.30, wave: .triangle) } }
    public func playPickup() { play("pickup") { blip(from: 620, to: 900, duration: 0.045, amp: 0.14, wave: .sine) } }
    public func playCapture() { play("capture") { zap() } }
    public func playCastle() { play("castle") { notes([660, 880], step: 0.06, length: 0.08, amp: 0.25, wave: .triangle) } }
    public func playCheck() { play("check") { notes([1046, 784, 1046], step: 0.07, length: 0.09, amp: 0.22, wave: .square) } }
    public func playStart() { play("start") { notes([523, 659, 784, 1046], step: 0.07, length: 0.12, amp: 0.22, wave: .triangle) } }
    public func playWin() { play("win") { notes([523, 659, 784, 1046, 1318, 1568], step: 0.09, length: 0.22, amp: 0.22, wave: .square) } }
    public func playLose() { play("lose") { notes([392, 330, 262, 196], step: 0.12, length: 0.2, amp: 0.2, wave: .triangle) } }
    public func playLevelUp() { play("lvl") { notes([784, 988, 1175, 1568, 1976], step: 0.06, length: 0.25, amp: 0.2, wave: .sine) } }

    public func playCombo(level: Int) {
        let l = max(1, min(8, level))
        let base = 440.0 * pow(2.0, Double(l) / 12.0 * 2)
        play("combo\(l)") { notes([base, base * 1.26, base * 1.5, base * 2], step: 0.045, length: 0.1, amp: 0.2, wave: .square) }
    }

    // MARK: - Synthesis

    private enum Wave { case sine, triangle, square }

    private func osc(_ wave: Wave, _ phase: Double) -> Double {
        switch wave {
        case .sine: return sin(phase)
        case .triangle: return 2 / .pi * asin(sin(phase))
        case .square: return sin(phase) >= 0 ? 0.55 : -0.55
        }
    }

    private func makeBuffer(duration: Double, _ fill: (UnsafeMutablePointer<Float>, Int) -> Void) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(sampleRate * duration)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let data = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = count
        fill(data, Int(count))
        return buf
    }

    private func blip(from f0: Double, to f1: Double, duration: Double, amp: Double, wave: Wave) -> AVAudioPCMBuffer? {
        makeBuffer(duration: duration) { data, n in
            var phase = 0.0
            for i in 0..<n {
                let t = Double(i) / sampleRate
                let k = t / duration
                let f = f0 + (f1 - f0) * k
                phase += 2 * .pi * f / sampleRate
                let env = min(1, t / 0.003) * pow(1 - k, 2)
                data[i] = Float(osc(wave, phase) * env * amp)
            }
        }
    }

    private func zap() -> AVAudioPCMBuffer? {
        let duration = 0.22
        return makeBuffer(duration: duration) { data, n in
            var phase = 0.0
            for i in 0..<n {
                let t = Double(i) / sampleRate
                let k = t / duration
                let f = 1800 * exp(-k * 3.2) + 120
                phase += 2 * .pi * f / sampleRate
                let env = min(1, t / 0.002) * pow(1 - k, 1.6)
                let noise = Double.random(in: -1...1) * exp(-t * 40) * 0.5
                data[i] = Float((osc(.square, phase) * 0.7 + noise) * env * 0.32)
            }
        }
    }

    private func notes(_ freqs: [Double], step: Double, length: Double, amp: Double, wave: Wave) -> AVAudioPCMBuffer? {
        let duration = step * Double(freqs.count - 1) + length
        return makeBuffer(duration: duration) { data, n in
            for i in 0..<n { data[i] = 0 }
            for (idx, f) in freqs.enumerated() {
                let start = Int(Double(idx) * step * sampleRate)
                let len = Int(length * sampleRate)
                var phase = 0.0
                for j in 0..<len where start + j < n {
                    let t = Double(j) / sampleRate
                    phase += 2 * .pi * f / sampleRate
                    let env = min(1, t / 0.004) * exp(-t * 9)
                    let vib = osc(wave, phase) + 0.3 * sin(phase * 2.005)
                    data[start + j] += Float(vib * env * amp * 0.8)
                }
            }
        }
    }
}

/// Looping background music (Artlist-generated Y2K arcade theme). Loud on the hub, ducked in-game.
@MainActor
public final class MusicPlayer {
    public static let shared = MusicPlayer()
    private var player: AVAudioPlayer?
    private var fadeTimer: Timer?

    public var isEnabled: Bool = true {
        didSet { isEnabled ? resume() : player?.pause() }
    }

    private init() {
        guard let url = MusicPlayer.locate("hub_theme.mp3") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        player?.volume = 0
        player?.prepareToPlay()
    }

    private static func locate(_ name: String) -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let res = Bundle.main.resourceURL { candidates.append(res.appendingPathComponent("Audio/\(name)")) }
        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<6 {
            candidates.append(dir.appendingPathComponent("Assets/Audio/\(name)"))
            dir = dir.deletingLastPathComponent()
        }
        var src = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<5 {
            candidates.append(src.appendingPathComponent("Assets/Audio/\(name)"))
            src = src.deletingLastPathComponent()
        }
        return candidates.first { fm.fileExists(atPath: $0.path) }
    }

    private var target: Float = 0.45

    /// hub = full volume, game = quiet bed under the board.
    public func setMood(hub: Bool) {
        target = hub ? 0.45 : 0.10
        resume()
    }

    private func resume() {
        guard isEnabled, let player else { return }
        if !player.isPlaying { player.play() }
        fadeTimer?.invalidate()
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] t in
            Task { @MainActor in
                guard let self, let p = self.player else { t.invalidate(); return }
                let step: Float = 0.02
                if abs(p.volume - self.target) <= step { p.volume = self.target; t.invalidate() }
                else { p.volume += p.volume < self.target ? step : -step }
            }
        }
    }
}
