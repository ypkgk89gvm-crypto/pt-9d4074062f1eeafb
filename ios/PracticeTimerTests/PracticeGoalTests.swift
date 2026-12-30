import XCTest
@testable import PracticeTimer

final class PracticeGoalTests: XCTestCase {
    func testTypedMinutesAcceptWholeNumbersInRange() {
        XCTAssertEqual(try PracticeGoal.parse("25").get(), 25)
        XCTAssertEqual(try PracticeGoal.parse(" 1 ").get(), 1)
        XCTAssertEqual(try PracticeGoal.parse("120").get(), 120)
    }

    func testTypedMinutesRejectZeroNegativeEmptyAndOutOfRange() {
        XCTAssertEqual(PracticeGoal.parse(""), .failure(.empty))
        XCTAssertEqual(PracticeGoal.parse("0"), .failure(.tooSmall))
        XCTAssertEqual(PracticeGoal.parse("-4"), .failure(.tooSmall))
        XCTAssertEqual(PracticeGoal.parse("121"), .failure(.tooLarge))
        XCTAssertEqual(PracticeGoal.parse("12.5"), .failure(.notAWholeNumber))
        XCTAssertEqual(PracticeGoal.parse("twenty"), .failure(.notAWholeNumber))
    }

    func testStepperClampStaysInsideRange() {
        XCTAssertEqual(PracticeGoal.clamp(0), 1)
        XCTAssertEqual(PracticeGoal.clamp(200), 120)
        XCTAssertEqual(PracticeGoal.clamp(30), 30)
    }

    func testInstrumentPresetsHaveDefaultPracticeGoals() {
        XCTAssertEqual(InstrumentPreset.piano.defaultMinutes, 30)
        XCTAssertEqual(InstrumentPreset.voice.defaultMinutes, 15)
        XCTAssertEqual(InstrumentPreset.trumpet.defaultMinutes, 25)
        for preset in InstrumentPreset.allCases {
            XCTAssertGreaterThanOrEqual(preset.defaultMinutes, PracticeGoal.minimum)
            XCTAssertLessThanOrEqual(preset.defaultMinutes, PracticeGoal.maximum)
        }
    }

    func testSavedPresetGoalOverridesBuiltInDefault() {
        let suite = "wpt.goal.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.defaultMinutes(for: .piano), 30)
        store.saveDefaultMinutes(45, for: .piano)
        XCTAssertEqual(store.defaultMinutes(for: .piano), 45)
        store.saveDefaultMinutes(0, for: .piano)
        XCTAssertEqual(store.defaultMinutes(for: .piano), 1)
        defaults.removePersistentDomain(forName: suite)
    }
}
