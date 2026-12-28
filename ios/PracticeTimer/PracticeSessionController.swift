import Combine
import Foundation
import UIKit

final class PracticeSessionController: ObservableObject {
    @Published var diagnostics = ClassifierDiagnostics.silent
    @Published var playedSeconds: Double = 0
    @Published var paused = false
    @Published var quietWarning: String = ""
    @Published var statusText: String = "Start playing!"
    @Published var finished = false
    @Published var endedBy: EndedBy?

    let profile: KidProfile
    let baseSeconds: Double
    let startedAt: Date
    let day: String

    private let profiles: ProfileStore
    private let logger: SessionLogger
    private let audio: AudioCaptureEngine
    private let metronome: MetronomeEngine
    private var lastTick = Date()
    private var heardAt = Date()
    private var countedAt = Date()
    private var savedAt = Date.distantPast
    private var tick: Timer?
    private var sessionLengthStart = Date()
    private let quietEnd: TimeInterval = 180
    var screenshotMode = false

    var totalSeconds: Double { baseSeconds + playedSeconds }
    var targetSeconds: Double { Double(profile.minutes) * 60 }
    var remainingSeconds: Double { max(0, targetSeconds - totalSeconds) }

    init(
        profile: KidProfile,
        profiles: ProfileStore,
        logger: SessionLogger,
        audio: AudioCaptureEngine,
        metronome: MetronomeEngine,
        screenshotMode: Bool = false
    ) {
        self.profile = profile
        self.profiles = profiles
        self.logger = logger
        self.audio = audio
        self.metronome = metronome
        self.screenshotMode = screenshotMode
        self.baseSeconds = profiles.doneSeconds(for: profile)
        self.startedAt = Date()
        self.day = TimeFormat.dayString()
        self.playedSeconds = 0
    }

    func start() {
        UIApplication.shared.isIdleTimerDisabled = true
        lastTick = Date()
        heardAt = Date()
        countedAt = Date()
        sessionLengthStart = Date()
        if screenshotMode {
            diagnostics = ClassifierDiagnostics(
                db: -28,
                harmonicity: 0.82,
                musicConfidence: 0.88,
                speechConfidence: 0.12,
                f0: 440,
                rms: 0.04,
                state: .playing,
                playing: true,
                gated: false
            )
            statusText = "🎵 Playing — keep it up!"
        } else {
            audio.onFrame = { [weak self] diag in
                self?.diagnostics = diag
            }
            audio.start()
        }
        tick = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.step()
        }
        if let tick { RunLoop.main.add(tick, forMode: .common) }
    }

    func togglePause() {
        paused.toggle()
        refreshStatus(playing: diagnostics.playing && !paused)
    }

    func end(why: EndedBy) {
        guard !finished else { return }
        finished = true
        endedBy = why
        tick?.invalidate()
        tick = nil
        metronome.stop()
        if !screenshotMode { audio.stop() }
        UIApplication.shared.isIdleTimerDisabled = false
        let total = totalSeconds
        profiles.saveDone(for: profile, seconds: total)
        if playedSeconds >= 1 || why == .done {
            let row = logger.makeRow(
                profile: profile,
                startedAt: startedAt,
                playedSeconds: playedSeconds,
                sessionLengthSeconds: Date().timeIntervalSince(sessionLengthStart),
                dayTotalSeconds: total,
                completed: total >= targetSeconds,
                endedBy: why
            )
            logger.log(row)
        }
    }

    func handleForeground() {
        audio.handleForeground()
        heardAt = Date()
        countedAt = Date()
        lastTick = Date()
    }

    private func step() {
        let now = Date()
        let dt = min(0.5, now.timeIntervalSince(lastTick))
        lastTick = now

        if screenshotMode {
            refreshStatus(playing: !paused)
            persistIfNeeded(now)
            return
        }

        if !audio.isHealthy {
            // Mic trouble is not silence: hold the 3-minute quiet clock.
            heardAt = now
            countedAt = now
            quietWarning = ""
            statusText = audio.needsTapToRecover
                ? "🎤 The mic stopped — tap to turn it back on"
                : "🎤 Reconnecting the mic…"
            persistIfNeeded(now)
            return
        }

        if diagnostics.rms > 0.008 || diagnostics.db > -48 {
            heardAt = now
        }

        let counting = diagnostics.playing && !paused
        if counting {
            playedSeconds += dt
            countedAt = now
        }
        refreshStatus(playing: counting)
        persistIfNeeded(now)

        if totalSeconds >= targetSeconds {
            end(why: .done)
            return
        }

        let quiet = now.timeIntervalSince(heardAt)
        let left = quietEnd - quiet
        if left <= 30 {
            quietWarning = "No sound… practice ends and saves in \(Int(ceil(max(0, left)))) s"
        } else {
            quietWarning = ""
        }
        if quiet >= quietEnd {
            end(why: .quiet)
        }
    }

    private func persistIfNeeded(_ now: Date) {
        if now.timeIntervalSince(savedAt) > 3 {
            savedAt = now
            profiles.saveDone(for: profile, seconds: totalSeconds)
        }
    }

    private func refreshStatus(playing: Bool) {
        if paused {
            statusText = "⏸ Paused — tap Resume to keep going"
        } else if playing {
            statusText = "🎵 Playing — keep it up!"
        } else if diagnostics.state == .talking {
            statusText = "💬 Ignoring talking — play your instrument"
        } else if diagnostics.state == .hum {
            statusText = "🔇 Ignoring a steady hum"
        } else if totalSeconds < 1 {
            statusText = "🎶 Start playing!"
        } else {
            statusText = "🎶 Waiting for you to play…"
        }
    }
}
