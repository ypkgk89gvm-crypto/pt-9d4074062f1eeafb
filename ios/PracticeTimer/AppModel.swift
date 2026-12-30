import Combine
import Foundation
import SwiftUI
import UIKit

enum AppScreen: Equatable {
    case home
    case ready(KidProfile)
    case practice
    case celebrate(KidProfile)
}

@MainActor
final class AppModel: ObservableObject {
    @Published var profiles: [KidProfile] = []
    @Published var screen: AppScreen = .home
    @Published var toast: String = ""
    @Published var toastWarn = false
    @Published var showSettings = false
    @Published var audioSettings: ClassifierSettings
    @Published var saveSettings: SaveDestinationSettings
    @Published var calendarSettings: CalendarIntegrationSettings
    @Published var micDenied = false
    @Published var showOnboarding = false

    let profileStore: ProfileStore
    let settingsStore: SettingsStore
    let logger: SessionLogger
    let classifier: MusicSpeechClassifier
    let audio: AudioCaptureEngine
    let metronome: MetronomeEngine
    let calendar: CalendarIntegration

    @Published var session: PracticeSessionController?

    let screenshotScreen: String?

    init(
        profileStore: ProfileStore = ProfileStore(),
        settingsStore: SettingsStore = SettingsStore(),
        screenshotScreen: String? = AppModel.readLaunchScreenshot()
    ) {
        self.profileStore = profileStore
        self.settingsStore = settingsStore
        self.logger = SessionLogger(settingsStore: settingsStore)
        self.classifier = MusicSpeechClassifier(settings: settingsStore.loadAudio())
        self.audio = AudioCaptureEngine(classifier: classifier)
        self.metronome = MetronomeEngine(settings: settingsStore)
        self.audio.attach(metronome: metronome)
        self.audioSettings = settingsStore.loadAudio()
        self.saveSettings = settingsStore.loadSaveDestination()
        self.calendarSettings = settingsStore.loadCalendar()
        self.calendar = CalendarIntegration(settingsStore: settingsStore, allowAccess: screenshotScreen == nil)
        self.screenshotScreen = screenshotScreen
        reloadProfiles()
        applyScreenshotIfNeeded()
        if screenshotScreen == nil {
            showOnboarding = profileStore.needsOnboarding
        }
        logger.flushQueue()
    }

    nonisolated static func readLaunchScreenshot() -> String? {
        if let env = ProcessInfo.processInfo.environment["SCREENSHOT_SCREEN"], !env.isEmpty {
            return env
        }
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-screenshotScreen"), idx + 1 < args.count {
            return args[idx + 1]
        }
        return nil
    }

    func reloadProfiles() {
        profiles = profileStore.loadProfiles()
    }

    func doneSeconds(_ profile: KidProfile) -> Double {
        profileStore.doneSeconds(for: profile)
    }

    func open(_ profile: KidProfile) {
        screen = .ready(profile)
        toast = ""
    }

    func startPractice(_ profile: KidProfile) {
        micDenied = false
        if screenshotScreen != nil {
            beginSession(profile, screenshot: true)
            return
        }
        audio.requestPermission { [weak self] granted in
            guard let self else { return }
            if granted {
                self.beginSession(profile, screenshot: false)
            } else {
                self.micDenied = true
            }
        }
    }

    private func beginSession(_ profile: KidProfile, screenshot: Bool) {
        var settings = audioSettings
        settings.instrumentPreset = InstrumentPreset.matching(instrument: profile.instrument)
        audio.apply(settings: settings)
        classifier.updateSettings(settings)
        let session = PracticeSessionController(
            profile: profile,
            profiles: profileStore,
            logger: logger,
            audio: audio,
            metronome: metronome,
            screenshotMode: screenshot
        )
        self.session = session
        screen = .practice
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        session.start()
        if screenshot {
            metronome.setBpm(80)
            // Do not start the audio engine here: Simulator CoreAudio can deadlock
            // if a second engine starts during first paint. The dock still shows.
        }
    }

    func endPractice() {
        guard let session else { return }
        session.end(why: .end)
        let total = session.totalSeconds
        let target = session.targetSeconds
        toast = "Saved! \(session.profile.name) · \(session.profile.instrument): \(TimeFormat.clock(total)) of \(TimeFormat.clock(target)) saved for today."
        toastWarn = false
        postCalendarIfNeeded(session)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        self.session = nil
        screen = .home
        reloadProfiles()
    }

    func handleSessionFinished() {
        guard let session, session.finished else { return }
        let why = session.endedBy ?? .end
        let profile = session.profile
        if why == .done {
            self.session = nil
            screen = .celebrate(profile)
        } else {
            let total = session.totalSeconds
            let target = session.targetSeconds
            if why == .quiet {
                toast = "No sound for 3 minutes, so practice was saved and ended. \(profile.name) · \(profile.instrument): \(TimeFormat.clock(total)) of \(TimeFormat.clock(target)) saved for today."
                toastWarn = true
            } else {
                toast = "Saved! \(profile.name) · \(profile.instrument): \(TimeFormat.clock(total)) of \(TimeFormat.clock(target)) saved for today."
                toastWarn = false
            }
            self.session = nil
            screen = .home
        }
        postCalendarIfNeeded(session)
        reloadProfiles()
    }

    private func postCalendarIfNeeded(_ session: PracticeSessionController) {
        let minutes = session.playedSeconds / 60
        guard minutes >= 0.1 else { return }
        calendar.postFinishedSession(
            name: session.profile.name,
            instrument: session.profile.instrument,
            minutes: minutes,
            startedAt: session.startedAt
        )
    }

    func backHome() {
        session = nil
        screen = .home
        reloadProfiles()
    }

    func saveAudioSettings(_ settings: ClassifierSettings) {
        audioSettings = settings
        settingsStore.saveAudio(settings)
        classifier.updateSettings(settings)
        audio.apply(settings: settings)
    }

    func saveDestination(_ settings: SaveDestinationSettings) {
        saveSettings = settings
        settingsStore.saveSaveDestination(settings)
        logger.flushQueue()
    }

    func defaultMinutes(for preset: InstrumentPreset) -> Int {
        settingsStore.defaultMinutes(for: preset)
    }

    func saveDefaultMinutes(_ minutes: Int, for preset: InstrumentPreset) {
        settingsStore.saveDefaultMinutes(minutes, for: preset)
    }

    func saveCalendarSettings(_ settings: CalendarIntegrationSettings) {
        calendarSettings = settings
        settingsStore.saveCalendar(settings)
    }

    func skipOnboarding() {
        profileStore.markOnboardingDone()
        showOnboarding = false
        reloadProfiles()
    }

    func rerunOnboarding() {
        profileStore.resetOnboardingFlag()
        showOnboarding = true
        screen = .home
    }

    func completeOnboarding(profile: KidProfile, calendar: CalendarIntegrationSettings, preset: InstrumentPreset) {
        if !profile.name.isEmpty {
            if let existing = profiles.first(where: { $0.name == profile.name && $0.instrument == profile.instrument }) {
                var updated = existing
                updated.minutes = profile.minutes
                updated.emoji = profile.emoji
                updated.colorHex = profile.colorHex
                updateProfile(updated)
            } else {
                addProfile(profile)
            }
        }
        saveCalendarSettings(calendar)
        var audio = audioSettings
        audio = preset.applyingDetectionDefaults(to: audio)
        saveAudioSettings(audio)
        profileStore.markOnboardingDone()
        showOnboarding = false
        reloadProfiles()
    }

    func addProfile(_ profile: KidProfile) {
        profileStore.add(profile)
        reloadProfiles()
    }

    func updateProfile(_ profile: KidProfile) {
        profileStore.update(profile)
        reloadProfiles()
    }

    func deleteProfile(_ profile: KidProfile) {
        profileStore.delete(id: profile.id)
        reloadProfiles()
    }

    private func applyScreenshotIfNeeded() {
        guard let shot = screenshotScreen else { return }
        switch shot {
        case "settings":
            // Present after the root view is on screen; SwiftUI ignores a cover
            // that is already true before the first frame.
            screen = .home
        case "timer":
            if let first = profiles.first {
                beginSession(first, screenshot: true)
            }
        case "celebrate":
            if let first = profiles.first {
                screen = .celebrate(first)
            }
        case "wizard", "onboarding", "goalEntry":
            showOnboarding = true
            screen = .home
        default:
            screen = .home
        }
        if profiles.isEmpty && shot != "wizard" && shot != "onboarding" && shot != "goalEntry" {
            // Screenshot fixtures only: keep cards visible without shipping family names.
            profiles = [
                KidProfile(name: "Player 1", instrument: "Piano", minutes: 20, emoji: "🎹", colorHex: "#C46B3A")
            ]
        }
    }
}
