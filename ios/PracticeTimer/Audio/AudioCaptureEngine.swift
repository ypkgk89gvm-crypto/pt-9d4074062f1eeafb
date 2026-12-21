import Accelerate
import AVFoundation
import Foundation

/// Microphone capture with interruption, route-change, and wake recovery.
final class AudioCaptureEngine: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isHealthy = false
    @Published private(set) var lastError: String?
    @Published private(set) var needsTapToRecover = false

    var onFrame: ((ClassifierDiagnostics) -> Void)?

    private let classifier: MusicSpeechClassifier
    private var engine: AVAudioEngine?
    private var lastBufferAt: TimeInterval = 0
    private var lastRMS: Float = -1
    private var sameRMSSince: TimeInterval = 0
    private var faintSince: TimeInterval = 0
    private var watchdog: Timer?
    private var recovering = false
    private var observers: [NSObjectProtocol] = []
    private var sampleRate: Double = 44100
    private var metronome: MetronomeEngine?
    private let queue = DispatchQueue(label: "practice.audio.classify")
    private var pending: [Float] = []
    private let fftSize = 2048
    private let hop = 1024

    init(classifier: MusicSpeechClassifier = MusicSpeechClassifier()) {
        self.classifier = classifier
        installObservers()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        stop()
    }

    func attach(metronome: MetronomeEngine) {
        self.metronome = metronome
    }

    func apply(settings: ClassifierSettings) {
        queue.async { self.classifier.updateSettings(settings) }
    }

    func requestPermission(completion: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { granted in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    func start() {
        lastError = nil
        needsTapToRecover = false
        // AVAudioEngine input setup can RPC-deadlock if it runs on the main thread
        // (especially Simulator). Keep capture startup off the UI thread.
        queue.async { [weak self] in
            guard let self else { return }
            self.configureSession()
            self.startEngine()
            DispatchQueue.main.async { self.startWatchdog() }
        }
    }

    func stop() {
        watchdog?.invalidate()
        watchdog = nil
        teardownEngine()
        isRunning = false
        isHealthy = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func recoverFromTap() {
        needsTapToRecover = false
        recover(reason: "tap")
    }

    func handleForeground() {
        if isRunning {
            recover(reason: "foreground")
        }
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]
            )
            try session.setPreferredSampleRate(44100)
            try session.setPreferredIOBufferDuration(0.023)
            try session.setActive(true, options: [])
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func startEngine() {
        teardownEngine()
        configureSession()
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        sampleRate = format.sampleRate > 0 ? format.sampleRate : 44100
        pending.removeAll()
        classifier.reset()

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(hop), format: format) { [weak self] buffer, _ in
            self?.handle(buffer: buffer)
        }
        do {
            try engine.start()
            self.engine = engine
            lastBufferAt = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                self.isRunning = true
                self.isHealthy = true
            }
        } catch {
            DispatchQueue.main.async {
                self.lastError = error.localizedDescription
                self.isRunning = false
                self.isHealthy = false
                self.needsTapToRecover = true
            }
        }
    }

    private func teardownEngine() {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
    }

    private func handle(buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let n = Int(buffer.frameLength)
        var samples = [Float](repeating: 0, count: n)
        for i in 0..<n { samples[i] = channel[i] }
        lastBufferAt = ProcessInfo.processInfo.systemUptime

        var rms: Float = 0
        samples.withUnsafeBufferPointer { ptr in
            vDSP_rmsqv(ptr.baseAddress!, 1, &rms, vDSP_Length(n))
        }
        noteHealth(rms: rms)

        queue.async { [weak self] in
            guard let self else { return }
            self.pending.append(contentsOf: samples)
            while self.pending.count >= self.fftSize {
                let frame = Array(self.pending.prefix(self.fftSize))
                self.pending.removeFirst(self.hop)
                let now = ProcessInfo.processInfo.systemUptime
                let gated = self.metronome?.isGated(frameDuration: Double(self.fftSize) / self.sampleRate) ?? false
                let result = self.classifier.process(
                    samples: frame,
                    sampleRate: self.sampleRate,
                    now: now,
                    gated: gated
                )
                DispatchQueue.main.async {
                    self.onFrame?(result)
                }
            }
        }
    }

    private func noteHealth(rms: Float) {
        let now = ProcessInfo.processInfo.systemUptime
        if lastRMS >= 0 && abs(rms - lastRMS) < 1e-9 {
            if sameRMSSince == 0 { sameRMSSince = now }
        } else {
            sameRMSSince = 0
        }
        lastRMS = rms
        if rms < 3e-5 {
            if faintSince == 0 { faintSince = now }
        } else {
            faintSince = 0
        }
        let stuck = sameRMSSince > 0 && now - sameRMSSince > 4
        let faint = faintSince > 0 && now - faintSince > 8
        DispatchQueue.main.async {
            self.isHealthy = self.isRunning && !stuck && !faint
        }
        if stuck || faint {
            recover(reason: stuck ? "stuck" : "faint")
        }
    }

    private func startWatchdog() {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tickWatchdog()
        }
        if let watchdog { RunLoop.main.add(watchdog, forMode: .common) }
    }

    private func tickWatchdog() {
        guard isRunning else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastBufferAt > 2.0 {
            isHealthy = false
            recover(reason: "watchdog")
        }
        if let engine, !engine.isRunning {
            isHealthy = false
            recover(reason: "engine-stopped")
        }
    }

    private func recover(reason: String) {
        guard !recovering else { return }
        recovering = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.startEngine()
            if !self.isRunning {
                self.needsTapToRecover = true
            }
            self.recovering = false
            _ = reason
        }
    }

    private func installObservers() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            self?.handleInterruption(note)
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.isRunning else { return }
            self.recover(reason: "route")
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.isRunning else { return }
            self.recover(reason: "media-reset")
        })
    }

    private func handleInterruption(_ note: Notification) {
        guard let info = note.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            isHealthy = false
        case .ended:
            if isRunning { recover(reason: "interruption-ended") }
        @unknown default:
            break
        }
    }
}
