import AVFoundation
import Foundation

/// Lookahead metronome. Clicks are short square-ish blips at 1100 / 1760 Hz.
final class MetronomeEngine: ObservableObject {
    static let bpmMin = 40
    static let bpmMax = 208
    static let clickDuration: TimeInterval = 0.03
    static let gateBefore: TimeInterval = 0.012
    static let gateAfter: TimeInterval = 0.09

    @Published private(set) var bpm: Int
    @Published private(set) var beats: Int
    @Published private(set) var isRunning = false
    @Published private(set) var currentBeat: Int = -1

    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var timer: Timer?
    private var nextBeatHost: TimeInterval = 0
    private var beatIndex = 0
    private var clickHostTimes: [TimeInterval] = []
    private var tapTimes: [TimeInterval] = []
    private let settings: SettingsStore

    init(settings: SettingsStore = SettingsStore()) {
        self.settings = settings
        self.bpm = settings.metroBpm
        self.beats = settings.metroBeats
    }

    func setBpm(_ value: Int) {
        bpm = min(Self.bpmMax, max(Self.bpmMin, value))
        settings.metroBpm = bpm
    }

    func setBeats(_ value: Int) {
        beats = value
        settings.metroBeats = value
        beatIndex = 0
        currentBeat = -1
    }

    func tap() {
        let t = ProcessInfo.processInfo.systemUptime
        if let last = tapTimes.last, t - last > 2 { tapTimes.removeAll() }
        tapTimes.append(t)
        if tapTimes.count > 6 { tapTimes.removeFirst() }
        if tapTimes.count >= 2 {
            var sum = 0.0
            for i in 1..<tapTimes.count { sum += tapTimes[i] - tapTimes[i - 1] }
            setBpm(Int((60.0 / (sum / Double(tapTimes.count - 1))).rounded()))
        }
    }

    func start() {
        stop()
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.45
        do {
            try engine.start()
            player.play()
        } catch {
            return
        }
        self.engine = engine
        self.player = player
        isRunning = true
        beatIndex = 0
        nextBeatHost = ProcessInfo.processInfo.systemUptime + 0.06
        schedule()
        timer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
            self?.schedule()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        currentBeat = -1
        clickHostTimes.removeAll()
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
    }

    func toggle() {
        if isRunning { stop() } else { start() }
    }

    /// True when a click (or its short echo) overlaps the mic frame ending now.
    func isGated(frameDuration: TimeInterval) -> Bool {
        guard isRunning else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        for t in clickHostTimes {
            if t - Self.gateBefore <= now && t + Self.gateAfter >= now - frameDuration {
                return true
            }
        }
        return false
    }

    private func schedule() {
        guard isRunning, let player, let engine else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let ahead = now + 0.12
        while nextBeatHost < ahead {
            let accent = beats > 0 && (beatIndex % beats == 0)
            playClick(player: player, engine: engine, accent: accent, hostTime: nextBeatHost)
            clickHostTimes.append(nextBeatHost)
            let beat = beats > 0 ? beatIndex % beats : 0
            let delay = max(0, nextBeatHost - now)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.isRunning else { return }
                self.currentBeat = beat
            }
            nextBeatHost += 60.0 / Double(bpm)
            beatIndex += 1
        }
        clickHostTimes.removeAll { $0 < now - 1 }
    }

    private func playClick(player: AVAudioPlayerNode, engine: AVAudioEngine, accent: Bool, hostTime: TimeInterval) {
        let sampleRate = 44100.0
        let frames = AVAudioFrameCount(sampleRate * (Self.clickDuration + 0.01))
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        let freq: Float = accent ? 1760 : 1100
        let amp: Float = accent ? 0.9 : 0.55
        if let data = buffer.floatChannelData?[0] {
            for i in 0..<Int(frames) {
                let t = Float(i) / Float(sampleRate)
                let env = exp(-t * 90)
                let square: Float = sin(2 * .pi * freq * t) >= 0 ? 1 : -1
                data[i] = square * amp * env
            }
        }
        let delay = max(0, hostTime - ProcessInfo.processInfo.systemUptime)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            player.scheduleBuffer(buffer, completionHandler: nil)
        }
        _ = engine
    }
}
