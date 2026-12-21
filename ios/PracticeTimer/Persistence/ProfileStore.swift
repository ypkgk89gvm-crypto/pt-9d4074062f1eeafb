import Foundation

/// Local persistence for kid+instrument profiles and today's accumulated playing seconds.
final class ProfileStore {
    static let profilesKey = "wpt.profiles"
    static let seededKey = "wpt.profiles.seeded"
    static let daysKey = "wpt.days"

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
        seedIfNeeded()
    }

    func seedIfNeeded() {
        if defaults.bool(forKey: Self.seededKey), loadProfiles().isEmpty == false {
            return
        }
        if loadProfiles().isEmpty {
            saveProfiles(KidProfile.familyDefaults)
        }
        defaults.set(true, forKey: Self.seededKey)
    }

    func loadProfiles() -> [KidProfile] {
        guard let data = defaults.data(forKey: Self.profilesKey) else { return [] }
        return (try? decoder.decode([KidProfile].self, from: data)) ?? []
    }

    func saveProfiles(_ profiles: [KidProfile]) {
        if let data = try? encoder.encode(profiles) {
            defaults.set(data, forKey: Self.profilesKey)
        }
    }

    @discardableResult
    func add(_ profile: KidProfile) -> [KidProfile] {
        var all = loadProfiles()
        all.append(profile)
        saveProfiles(all)
        return all
    }

    @discardableResult
    func update(_ profile: KidProfile) -> [KidProfile] {
        var all = loadProfiles()
        if let idx = all.firstIndex(where: { $0.id == profile.id }) {
            all[idx] = profile
            saveProfiles(all)
        }
        return all
    }

    @discardableResult
    func delete(id: UUID) -> [KidProfile] {
        var all = loadProfiles()
        all.removeAll { $0.id == id }
        saveProfiles(all)
        return all
    }

    func dayKey(_ date: Date = Date()) -> String {
        "wpt.day." + TimeFormat.dayString(date, calendar: calendar)
    }

    func doneSeconds(for profile: KidProfile, on date: Date = Date()) -> Double {
        let map = dayMap(on: date)
        return map[profile.key] ?? 0
    }

    func saveDone(for profile: KidProfile, seconds: Double, on date: Date = Date()) {
        var map = dayMap(on: date)
        let rounded = (seconds * 10).rounded() / 10
        map[profile.key] = max(map[profile.key] ?? 0, rounded)
        if let data = try? encoder.encode(map) {
            defaults.set(data, forKey: dayKey(date))
        }
        rememberDay(TimeFormat.dayString(date, calendar: calendar))
    }

    func dayMap(on date: Date = Date()) -> [String: Double] {
        guard let data = defaults.data(forKey: dayKey(date)) else { return [:] }
        return (try? decoder.decode([String: Double].self, from: data)) ?? [:]
    }

    private func rememberDay(_ day: String) {
        var days = defaults.stringArray(forKey: Self.daysKey) ?? []
        if !days.contains(day) {
            days.append(day)
            days.sort()
            while days.count > 14 {
                let old = days.removeFirst()
                defaults.removeObject(forKey: "wpt.day." + old)
            }
            defaults.set(days, forKey: Self.daysKey)
        }
    }
}
