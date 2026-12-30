import XCTest
@testable import PracticeTimer

final class InstrumentAndCalendarTests: XCTestCase {
    func testPresetListCoversCommonInstrumentsAndCustom() {
        let titles = InstrumentPreset.allCases.map(\.title)
        for name in ["Piano", "Guitar", "Bass", "Violin", "Viola", "Cello", "Flute", "Clarinet", "Saxophone", "Trumpet", "Trombone", "French horn", "Drums / percussion", "Voice", "Ukulele", "Harp", "Other / custom"] {
            XCTAssertTrue(titles.contains(name), "missing \(name)")
        }
    }

    func testMatchingAndDetectionDefaults() {
        XCTAssertEqual(InstrumentPreset.matching(instrument: "French Horn"), .frenchHorn)
        XCTAssertEqual(InstrumentPreset.matching(instrument: "sax"), .saxophone)
        XCTAssertEqual(InstrumentPreset.matching(instrument: "custom"), .general)
        XCTAssertEqual(InstrumentPreset.matching(instrument: "Piano").preferredRange.lo, 80)
        XCTAssertGreaterThan(InstrumentPreset.drums.suggestedSensitivity, InstrumentPreset.piano.suggestedSensitivity)
        XCTAssertLessThan(InstrumentPreset.voice.suggestedSpeechStrictness, InstrumentPreset.flute.suggestedSpeechStrictness)
        let applied = InstrumentPreset.cello.applyingDetectionDefaults(to: .default)
        XCTAssertEqual(applied.instrumentPreset, .cello)
        XCTAssertEqual(applied.sensitivity, InstrumentPreset.cello.suggestedSensitivity)
    }

    func testCalendarDraftUsesMusicianInstrumentAndMinutes() {
        let start = Date(timeIntervalSince1970: 1_767_000_000)
        let draft = CalendarEventDraft.make(name: "Player 1", instrument: "Violin", minutes: 12.5, startedAt: start)
        XCTAssertEqual(draft.title, "Practice: Player 1 · Violin")
        XCTAssertTrue(draft.notes.contains("12.5"))
        XCTAssertEqual(draft.end.timeIntervalSince(draft.start), 12.5 * 60, accuracy: 0.1)
        XCTAssertEqual(FamilyDisplayHook.supportedPath, "calendar-sync")
    }

    func testCalendarIntegrationDefaultsOff() {
        XCTAssertFalse(CalendarIntegrationSettings.default.enabled)
        let suite = "wpt.cal.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SettingsStore(defaults: defaults)
        XCTAssertFalse(store.loadCalendar().enabled)
        defaults.removePersistentDomain(forName: suite)
    }
}
