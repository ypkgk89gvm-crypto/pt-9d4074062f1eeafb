import Foundation
import SwiftUI

struct KidProfile: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var instrument: String
    var minutes: Int
    var emoji: String
    var colorHex: String

    init(
        id: UUID = UUID(),
        name: String,
        instrument: String,
        minutes: Int,
        emoji: String,
        colorHex: String
    ) {
        self.id = id
        self.name = name
        self.instrument = instrument
        self.minutes = minutes
        self.emoji = emoji
        self.colorHex = colorHex
    }

    var key: String { "\(name)|\(instrument)" }

    var color: Color { Color(hex: colorHex) }

    static let familyDefaults: [KidProfile] = [
        KidProfile(name: "Abram", instrument: "Piano", minutes: 40, emoji: "🎹", colorHex: "#7C6CF2"),
        KidProfile(name: "Abram", instrument: "Trumpet", minutes: 25, emoji: "🎺", colorHex: "#C46E1A"),
        KidProfile(name: "Eden", instrument: "Piano", minutes: 20, emoji: "🎹", colorHex: "#F06292"),
        KidProfile(name: "Ellis", instrument: "Violin", minutes: 20, emoji: "🎻", colorHex: "#26A69A")
    ]
}

enum InstrumentPreset: String, Codable, CaseIterable, Identifiable {
    case piano = "Piano"
    case violin = "Violin"
    case trumpet = "Trumpet"
    case general = "General"

    var id: String { rawValue }

    static func matching(instrument: String) -> InstrumentPreset {
        switch instrument.lowercased() {
        case "piano": return .piano
        case "violin": return .violin
        case "trumpet": return .trumpet
        default: return .general
        }
    }

    /// Preferred fundamental range. A clear tone outside the range still counts.
    var preferredRange: (lo: Float, hi: Float) {
        switch self {
        case .piano: return (80, 2200)
        case .violin: return (190, 3200)
        case .trumpet: return (145, 1600)
        case .general: return (70, 3200)
        }
    }
}

enum ListeningState: String, Codable, Equatable {
    case playing
    case talking
    case silence
    case hum

    var label: String {
        switch self {
        case .playing: return "Playing"
        case .talking: return "Talking"
        case .silence: return "Silence"
        case .hum: return "Hum"
        }
    }
}

struct ClassifierSettings: Codable, Equatable {
    /// 1 = only loud playing counts, 10 = quiet playing still counts.
    var sensitivity: Double
    /// 1 = lenient (speech may count), 10 = strict (talking is ignored).
    var speechStrictness: Double
    var instrumentPreset: InstrumentPreset
    var quietMs: Double

    static let `default` = ClassifierSettings(
        sensitivity: 5,
        speechStrictness: 6,
        instrumentPreset: .general,
        quietMs: 2500
    )
}

struct ClassifierDiagnostics: Equatable {
    var db: Float
    var harmonicity: Float
    var musicConfidence: Float
    var speechConfidence: Float
    var f0: Float
    var rms: Float
    var state: ListeningState
    var playing: Bool
    var gated: Bool

    static let silent = ClassifierDiagnostics(
        db: -80,
        harmonicity: 0,
        musicConfidence: 0,
        speechConfidence: 0,
        f0: 0,
        rms: 0,
        state: .silence,
        playing: false,
        gated: false
    )
}

enum SaveDestinationKind: String, Codable, CaseIterable, Identifiable {
    case local
    case filesFolder
    case webhook

    var id: String { rawValue }

    var title: String {
        switch self {
        case .local: return "Local App Storage"
        case .filesFolder: return "Files / iCloud Drive folder"
        case .webhook: return "Custom HTTP Endpoint"
        }
    }
}

struct SaveDestinationSettings: Codable, Equatable {
    var kind: SaveDestinationKind
    var webhookURL: String
    var folderBookmark: Data?
    var folderDisplayName: String

    static let `default` = SaveDestinationSettings(
        kind: .local,
        webhookURL: "",
        folderBookmark: nil,
        folderDisplayName: ""
    )
}

struct SessionLogRow: Codable, Equatable {
    var date: String
    var start: String
    var kid: String
    var instrument: String
    var target: Int
    var actual: Double
    var completed: String
    var length: Double
    var id: String
    var coaching: String
    var dayTotal: Double
    var endedBy: String

    static let csvHeaders = [
        "Date", "Start time", "Kid", "Instrument", "Target minutes",
        "Actual playing minutes", "Completed", "Session length (min)",
        "Session ID", "Coaching", "Day total (min)", "Ended by"
    ]

    var csvFields: [String] {
        [
            date, start, kid, instrument, String(target),
            String(actual), completed, String(length),
            id, coaching, String(dayTotal), endedBy
        ]
    }
}

struct WebhookPayload: Codable, Equatable {
    var rows: [SessionLogRow]
}

enum EndedBy: String {
    case done
    case end
    case quiet
    case closed
    case mic
}

extension Color {
    init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value & 0xFF0000) >> 16) / 255
        let g = Double((value & 0x00FF00) >> 8) / 255
        let b = Double(value & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b)
    }

    func toHex() -> String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

enum TimeFormat {
    static func clock(_ seconds: Double) -> String {
        let sec = max(0, Int(ceil(seconds)))
        return String(format: "%d:%02d", sec / 60, sec % 60)
    }

    static func dayString(_ date: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func startTime(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}
