import Foundation

final class SettingsStore {
    static let audioKey = "wpt.audioSettings"
    static let saveKey = "wpt.saveDestination"
    static let metroBpmKey = "wpt.metroBpm"
    static let metroBeatsKey = "wpt.metroBeats"
    static let queueKey = "wpt.webhookQueue"
    static let liveKey = "wpt.liveSession"
    static let calendarKey = "wpt.calendarIntegration"
    static let presetGoalsKey = "wpt.presetGoals"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadAudio() -> ClassifierSettings {
        guard let data = defaults.data(forKey: Self.audioKey),
              let value = try? decoder.decode(ClassifierSettings.self, from: data) else {
            return .default
        }
        return value
    }

    func saveAudio(_ settings: ClassifierSettings) {
        if let data = try? encoder.encode(settings) {
            defaults.set(data, forKey: Self.audioKey)
        }
    }

    func loadSaveDestination() -> SaveDestinationSettings {
        guard let data = defaults.data(forKey: Self.saveKey),
              let value = try? decoder.decode(SaveDestinationSettings.self, from: data) else {
            return .default
        }
        return value
    }

    func saveSaveDestination(_ settings: SaveDestinationSettings) {
        if let data = try? encoder.encode(settings) {
            defaults.set(data, forKey: Self.saveKey)
        }
    }

    var metroBpm: Int {
        get {
            let v = defaults.object(forKey: Self.metroBpmKey) as? Int ?? 80
            return min(208, max(40, v))
        }
        set { defaults.set(min(208, max(40, newValue)), forKey: Self.metroBpmKey) }
    }

    var metroBeats: Int {
        get { defaults.object(forKey: Self.metroBeatsKey) as? Int ?? 4 }
        set { defaults.set(newValue, forKey: Self.metroBeatsKey) }
    }

    func defaultMinutes(for preset: InstrumentPreset) -> Int {
        let stored = loadPresetGoals()[preset.rawValue]
        return PracticeGoal.clamp(stored ?? preset.defaultMinutes)
    }

    func saveDefaultMinutes(_ minutes: Int, for preset: InstrumentPreset) {
        var goals = loadPresetGoals()
        goals[preset.rawValue] = PracticeGoal.clamp(minutes)
        if let data = try? encoder.encode(goals) {
            defaults.set(data, forKey: Self.presetGoalsKey)
        }
    }

    func loadPresetGoals() -> [String: Int] {
        guard let data = defaults.data(forKey: Self.presetGoalsKey),
              let value = try? decoder.decode([String: Int].self, from: data) else {
            return [:]
        }
        return value
    }

    func loadCalendar() -> CalendarIntegrationSettings {
        guard let data = defaults.data(forKey: Self.calendarKey),
              let value = try? decoder.decode(CalendarIntegrationSettings.self, from: data) else {
            return .default
        }
        return value
    }

    func saveCalendar(_ settings: CalendarIntegrationSettings) {
        if let data = try? encoder.encode(settings) {
            defaults.set(data, forKey: Self.calendarKey)
        }
    }

    func loadQueue() -> [SessionLogRow] {
        guard let data = defaults.data(forKey: Self.queueKey) else { return [] }
        return (try? decoder.decode([SessionLogRow].self, from: data)) ?? []
    }

    func saveQueue(_ rows: [SessionLogRow]) {
        if let data = try? encoder.encode(rows) {
            defaults.set(data, forKey: Self.queueKey)
        }
    }
}
