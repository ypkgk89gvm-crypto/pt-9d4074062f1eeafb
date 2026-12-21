import Foundation

protocol SessionLogWriting {
    func append(row: SessionLogRow) throws
}

/// Writes practice sessions to local files, a user-picked folder, and/or a webhook.
/// Tests inject a temporary directory and never hit a live Google Sheet.
final class SessionLogger {
    private let fileManager: FileManager
    private let settingsStore: SettingsStore
    private let localDirectory: URL
    private let session: URLSession
    private let allowNetwork: Bool

    init(
        settingsStore: SettingsStore,
        localDirectory: URL? = nil,
        fileManager: FileManager = .default,
        session: URLSession = .shared,
        allowNetwork: Bool = true
    ) {
        self.settingsStore = settingsStore
        self.fileManager = fileManager
        self.session = session
        self.allowNetwork = allowNetwork
        if let localDirectory {
            self.localDirectory = localDirectory
        } else {
            let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.localDirectory = docs.appendingPathComponent("PracticeLogs", isDirectory: true)
        }
    }

    var localCSVURL: URL { localDirectory.appendingPathComponent("practice-log.csv") }
    var localJSONURL: URL { localDirectory.appendingPathComponent("practice-log.json") }

    func makeRow(
        profile: KidProfile,
        startedAt: Date,
        playedSeconds: Double,
        sessionLengthSeconds: Double,
        dayTotalSeconds: Double,
        completed: Bool,
        endedBy: EndedBy,
        calendar: Calendar = .current
    ) -> SessionLogRow {
        SessionLogRow(
            date: TimeFormat.dayString(startedAt, calendar: calendar),
            start: TimeFormat.startTime(startedAt, calendar: calendar),
            kid: profile.name,
            instrument: profile.instrument,
            target: profile.minutes,
            actual: (playedSeconds / 60 * 10).rounded() / 10,
            completed: completed ? "Yes" : "No",
            length: (sessionLengthSeconds / 60 * 10).rounded() / 10,
            id: "\(Int(startedAt.timeIntervalSince1970 * 1000))-\(profile.name)-\(profile.instrument)",
            coaching: "",
            dayTotal: (dayTotalSeconds / 60 * 10).rounded() / 10,
            endedBy: endedBy.rawValue
        )
    }

    static func webhookBody(rows: [SessionLogRow]) throws -> Data {
        try JSONEncoder().encode(WebhookPayload(rows: rows))
    }

    static func csvLine(_ fields: [String]) -> String {
        fields.map(escapeCSV).joined(separator: ",")
    }

    static func escapeCSV(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    func log(_ row: SessionLogRow) {
        let dest = settingsStore.loadSaveDestination()
        switch dest.kind {
        case .local:
            try? write(row: row, to: localDirectory)
        case .filesFolder:
            if let folder = resolveFolder(dest) {
                let accessed = folder.startAccessingSecurityScopedResource()
                defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
                try? write(row: row, to: folder)
            } else {
                try? write(row: row, to: localDirectory)
            }
        case .webhook:
            try? write(row: row, to: localDirectory)
            enqueue(row)
            flushQueue()
        }
    }

    func write(row: SessionLogRow, to directory: URL) throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try appendCSV(row: row, file: directory.appendingPathComponent("practice-log.csv"))
        try appendJSON(row: row, file: directory.appendingPathComponent("practice-log.json"))
    }

    func appendCSV(row: SessionLogRow, file: URL) throws {
        let line = Self.csvLine(row.csvFields) + "\n"
        if fileManager.fileExists(atPath: file.path) {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            if let data = line.data(using: .utf8) {
                try handle.write(contentsOf: data)
            }
        } else {
            let header = Self.csvLine(SessionLogRow.csvHeaders) + "\n"
            try (header + line).write(to: file, atomically: true, encoding: .utf8)
        }
    }

    func appendJSON(row: SessionLogRow, file: URL) throws {
        var rows: [SessionLogRow] = []
        if fileManager.fileExists(atPath: file.path),
           let data = try? Data(contentsOf: file),
           let decoded = try? JSONDecoder().decode([SessionLogRow].self, from: data) {
            rows = decoded
        }
        if rows.contains(where: { $0.id == row.id }) { return }
        rows.append(row)
        let data = try JSONEncoder.pretty.encode(rows)
        try data.write(to: file, options: .atomic)
    }

    func enqueue(_ row: SessionLogRow) {
        var queue = settingsStore.loadQueue()
        if queue.contains(where: { $0.id == row.id }) { return }
        queue.append(row)
        settingsStore.saveQueue(queue)
    }

    func flushQueue(completion: ((Bool) -> Void)? = nil) {
        let dest = settingsStore.loadSaveDestination()
        let queue = settingsStore.loadQueue()
        guard dest.kind == .webhook,
              allowNetwork,
              let url = URL(string: dest.webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              !dest.webhookURL.isEmpty,
              !queue.isEmpty else {
            completion?(false)
            return
        }
        // Never post during unit tests: allowNetwork is false there.
        guard let body = try? Self.webhookBody(rows: queue) else {
            completion?(false)
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        session.dataTask(with: request) { [weak self] _, response, error in
            guard let self else { return }
            let ok = error == nil && ((response as? HTTPURLResponse).map { (200..<400).contains($0.statusCode) } ?? true)
            if ok {
                let remaining = self.settingsStore.loadQueue().filter { queued in
                    !queue.contains(where: { $0.id == queued.id })
                }
                self.settingsStore.saveQueue(remaining)
            }
            completion?(ok)
        }.resume()
    }

    func resolveFolder(_ dest: SaveDestinationSettings) -> URL? {
        guard let data = dest.folderBookmark else { return nil }
        var stale = false
        return try? URL(
            resolvingBookmarkData: data,
            options: [.withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
    }

    func bookmark(for folder: URL) throws -> Data {
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        return try folder.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }
}

private extension JSONEncoder {
    static let pretty: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
}
