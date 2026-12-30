import XCTest
@testable import PracticeTimer

final class SessionLoggerTests: XCTestCase {
    var defaults: UserDefaults!
    var suite: String!
    var tempDir: URL!
    var settings: SettingsStore!
    var logger: SessionLogger!

    override func setUp() {
        super.setUp()
        suite = "wpt.logtests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        settings = SettingsStore(defaults: defaults)
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        logger = SessionLogger(
            settingsStore: settings,
            localDirectory: tempDir,
            allowNetwork: false
        )
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testLocalCSVAndJSONWriting() throws {
        let profile = KidProfile(name: "Player 1", instrument: "Piano", minutes: 20, emoji: "🎹", colorHex: "#C46B3A")
        let started = Date(timeIntervalSince1970: 1_767_000_000)
        let row = logger.makeRow(
            profile: profile,
            startedAt: started,
            playedSeconds: 90,
            sessionLengthSeconds: 140,
            dayTotalSeconds: 90,
            completed: false,
            endedBy: .end
        )
        XCTAssertEqual(row.kid, "Player 1")
        XCTAssertEqual(row.instrument, "Piano")
        XCTAssertEqual(row.target, 20)
        XCTAssertEqual(row.actual, 1.5)
        XCTAssertEqual(row.completed, "No")
        XCTAssertEqual(row.endedBy, "end")

        try logger.write(row: row, to: tempDir)
        let csv = try String(contentsOf: logger.localCSVURL, encoding: .utf8)
        XCTAssertTrue(csv.contains("Date,Start time,Kid,Instrument"))
        XCTAssertTrue(csv.contains("Player 1,Piano,20,1.5,No"))

        let data = try Data(contentsOf: logger.localJSONURL)
        let rows = try JSONDecoder().decode([SessionLogRow].self, from: data)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].id, row.id)

        // Second write appends, duplicate id is ignored in JSON.
        try logger.write(row: row, to: tempDir)
        let rows2 = try JSONDecoder().decode([SessionLogRow].self, from: Data(contentsOf: logger.localJSONURL))
        XCTAssertEqual(rows2.count, 1)
        let csv2 = try String(contentsOf: logger.localCSVURL, encoding: .utf8)
        XCTAssertEqual(csv2.split(separator: "\n").count, 3)
    }

    func testWebhookPayloadFormattingMatchesAppsScript() throws {
        let row = SessionLogRow(
            date: "2026-01-15",
            start: "16:05",
            kid: "Player 1",
            instrument: "Trumpet",
            target: 25,
            actual: 25,
            completed: "Yes",
            length: 31.2,
            id: "123-Player 1-Trumpet",
            coaching: "",
            dayTotal: 25,
            endedBy: "done"
        )
        let data = try SessionLogger.webhookBody(rows: [row])
        let obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let rows = obj["rows"] as! [[String: Any]]
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0]["kid"] as? String, "Player 1")
        XCTAssertEqual(rows[0]["instrument"] as? String, "Trumpet")
        XCTAssertEqual(rows[0]["target"] as? Int, 25)
        XCTAssertEqual(rows[0]["completed"] as? String, "Yes")
        XCTAssertEqual(rows[0]["endedBy"] as? String, "done")
        XCTAssertNil(rows[0]["audio"])
        XCTAssertNil(obj["samples"])

        // Queue locally; allowNetwork false means flush never posts.
        var dest = SaveDestinationSettings.default
        dest.kind = .webhook
        dest.webhookURL = "https://example.invalid/practice-log"
        settings.saveSaveDestination(dest)
        logger.log(row)
        XCTAssertEqual(settings.loadQueue().count, 1)
        logger.flushQueue()
        XCTAssertEqual(settings.loadQueue().count, 1, "tests must not post or clear the queue via the network")
    }

    func testCSVEscaping() {
        XCTAssertEqual(SessionLogger.escapeCSV("Piano"), "Piano")
        XCTAssertEqual(SessionLogger.escapeCSV("A,B"), "\"A,B\"")
        XCTAssertEqual(SessionLogger.csvLine(["a", "b,c"]), "a,\"b,c\"")
    }
}
