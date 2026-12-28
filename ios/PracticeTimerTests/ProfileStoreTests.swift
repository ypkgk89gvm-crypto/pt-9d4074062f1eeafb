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

    func testFirstLaunchSeedsFamilyDefaults() {
        let profiles = store.loadProfiles()
        XCTAssertEqual(profiles.count, 4)
        XCTAssertTrue(profiles.contains { $0.name == "Abram" && $0.instrument == "Piano" && $0.minutes == 40 && $0.emoji == "🎹" && $0.colorHex == "#7C6CF2" })
        XCTAssertTrue(profiles.contains { $0.name == "Abram" && $0.instrument == "Trumpet" && $0.minutes == 25 && $0.emoji == "🎺" && $0.colorHex == "#C46E1A" })
        XCTAssertTrue(profiles.contains { $0.name == "Eden" && $0.instrument == "Piano" && $0.minutes == 20 && $0.emoji == "🎹" && $0.colorHex == "#F06292" })
        XCTAssertTrue(profiles.contains { $0.name == "Ellis" && $0.instrument == "Violin" && $0.minutes == 20 && $0.emoji == "🎻" && $0.colorHex == "#26A69A" })
    }

    func testCRUDPersistsAcrossReload() {
        var extra = KidProfile(name: "Mia", instrument: "Cello", minutes: 15, emoji: "🎻", colorHex: "#5C6BC0")
        store.add(extra)
        XCTAssertEqual(store.loadProfiles().count, 5)

        extra.minutes = 18
        extra.emoji = "🎼"
        store.update(extra)
        let reloaded = ProfileStore(defaults: defaults)
        let mia = reloaded.loadProfiles().first { $0.id == extra.id }
        XCTAssertEqual(mia?.minutes, 18)
        XCTAssertEqual(mia?.emoji, "🎼")

        reloaded.delete(id: extra.id)
        XCTAssertEqual(ProfileStore(defaults: defaults).loadProfiles().count, 4)
        XCTAssertFalse(ProfileStore(defaults: defaults).loadProfiles().contains { $0.name == "Mia" })
    }

    func testResumeTodayTotalsByLocalCalendarDate() {
        let piano = store.loadProfiles().first { $0.name == "Abram" && $0.instrument == "Piano" }!
        let trumpet = store.loadProfiles().first { $0.name == "Abram" && $0.instrument == "Trumpet" }!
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
