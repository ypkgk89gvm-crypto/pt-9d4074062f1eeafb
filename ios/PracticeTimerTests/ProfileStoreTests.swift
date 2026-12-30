import XCTest
@testable import PracticeTimer

final class ProfileStoreTests: XCTestCase {
    var defaults: UserDefaults!
    var store: ProfileStore!
    var suite: String!

    override func setUp() {
        super.setUp()
        suite = "wpt.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = ProfileStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testFirstLaunchStartsEmptyAndNeedsOnboarding() {
        XCTAssertTrue(store.loadProfiles().isEmpty)
        XCTAssertTrue(store.needsOnboarding)
        let blob = String(data: defaults.data(forKey: ProfileStore.profilesKey) ?? Data(), encoding: .utf8) ?? ""
        XCTAssertFalse(blob.contains("Abram"))
        XCTAssertFalse(blob.contains("Eden"))
        XCTAssertFalse(blob.contains("Ellis"))
    }

    func testExistingSavedProfilesAreKeptAndSkipOnboarding() {
        let saved = [
            KidProfile(name: "Alex", instrument: "Cello", minutes: 30, emoji: "🎻", colorHex: "#2F6F8F")
        ]
        defaults.set(try! JSONEncoder().encode(saved), forKey: ProfileStore.profilesKey)
        defaults.set(true, forKey: ProfileStore.seededKey)
        let migrated = ProfileStore(defaults: defaults)
        XCTAssertEqual(migrated.loadProfiles().count, 1)
        XCTAssertEqual(migrated.loadProfiles().first?.name, "Alex")
        XCTAssertEqual(migrated.loadProfiles().first?.minutes, 30)
        XCTAssertFalse(migrated.needsOnboarding)
        XCTAssertEqual(migrated.doneSeconds(for: saved[0]), 0)
    }

    func testCRUDPersistsAcrossReload() {
        var extra = KidProfile(name: "Player 1", instrument: "Cello", minutes: 15, emoji: "🎻", colorHex: "#5C6BC0")
        store.add(extra)
        XCTAssertEqual(store.loadProfiles().count, 1)

        extra.minutes = 18
        extra.emoji = "🎼"
        store.update(extra)
        let reloaded = ProfileStore(defaults: defaults)
        let player = reloaded.loadProfiles().first { $0.id == extra.id }
        XCTAssertEqual(player?.minutes, 18)
        XCTAssertEqual(player?.emoji, "🎼")

        reloaded.delete(id: extra.id)
        XCTAssertEqual(ProfileStore(defaults: defaults).loadProfiles().count, 0)
        XCTAssertFalse(ProfileStore(defaults: defaults).loadProfiles().contains { $0.name == "Player 1" })
    }

    func testResumeTodayTotalsByLocalCalendarDate() {
        let piano = KidProfile(name: "Player 1", instrument: "Piano", minutes: 20, emoji: "🎹", colorHex: "#C46B3A")
        let trumpet = KidProfile(name: "Player 1", instrument: "Trumpet", minutes: 20, emoji: "🎺", colorHex: "#2F6F8F")
        store.add(piano)
        store.add(trumpet)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let store = ProfileStore(defaults: defaults, calendar: cal)

        let day1 = Date(timeIntervalSince1970: 1_767_000_000) // stable instant
        store.saveDone(for: piano, seconds: 125.4, on: day1)
        store.saveDone(for: piano, seconds: 90, on: day1) // never goes backwards
        store.saveDone(for: trumpet, seconds: 40, on: day1)
        XCTAssertEqual(store.doneSeconds(for: piano, on: day1), 125.4, accuracy: 0.01)
        XCTAssertEqual(store.doneSeconds(for: trumpet, on: day1), 40, accuracy: 0.01)

        let day2 = day1.addingTimeInterval(60 * 60 * 24)
        XCTAssertEqual(store.doneSeconds(for: piano, on: day2), 0)

        let again = ProfileStore(defaults: defaults, calendar: cal)
        XCTAssertEqual(again.doneSeconds(for: piano, on: day1), 125.4, accuracy: 0.01)
    }
}
