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

    static let palette: [String] = [
        "#C46B3A", "#2F6F8F", "#3D8B6E", "#8B5E83", "#C4922A", "#4F6D7A", "#B85C38", "#5C6B4A"
    ]

    static let avatarChoices: [String] = [
        "🎹", "🎸", "🎻", "🎺", "🥁", "🎤", "🎷", "🪕", "🎼", "🎵", "⭐️", "🌟"
    ]

    static func blank(index: Int = 0) -> KidProfile {
        KidProfile(
            name: "",
            instrument: InstrumentPreset.piano.rawValue,
            minutes: 20,
            emoji: InstrumentPreset.piano.emoji,
            colorHex: palette[index % palette.count]
        )
    }

    static func playerOne() -> KidProfile {
        KidProfile(
            name: "Player 1",
            instrument: InstrumentPreset.piano.rawValue,
            minutes: 20,
            emoji: InstrumentPreset.piano.emoji,
            colorHex: palette[0]
        )
    }
}

enum InstrumentPreset: String, Codable, CaseIterable, Identifiable {
    case piano = "Piano"
    case guitar = "Guitar"
    case bass = "Bass"
    case violin = "Violin"
    case viola = "Viola"
    case cello = "Cello"
    case flute = "Flute"
    case clarinet = "Clarinet"
    case saxophone = "Saxophone"
    case trumpet = "Trumpet"
    case trombone = "Trombone"
    case frenchHorn = "French horn"
    case drums = "Drums / percussion"
    case voice = "Voice"
    case ukulele = "Ukulele"
    case harp = "Harp"
    case general = "General"

    var id: String { rawValue }

    var title: String {
        self == .general ? "Other / custom" : rawValue
    }

    var emoji: String {
        switch self {
        case .piano: return "🎹"
        case .guitar, .bass, .ukulele: return "🎸"
        case .violin, .viola, .cello, .harp: return "🎻"
        case .flute, .clarinet: return "🎶"
        case .saxophone: return "🎷"
        case .trumpet, .trombone, .frenchHorn: return "🎺"
        case .drums: return "🥁"
        case .voice: return "🎤"
        case .general: return "🎵"
        }
    }

    var symbolName: String {
        switch self {
        case .piano: return "pianokeys"
        case .guitar, .bass, .ukulele, .harp: return "guitars"
        case .violin, .viola, .cello: return "music.quarternote.3"
        case .flute, .clarinet, .saxophone: return "music.note"
        case .trumpet, .trombone, .frenchHorn: return "music.mic"
        case .drums: return "drum"
        case .voice: return "music.mic"
        case .general: return "music.note.list"
        }
    }

    static func matching(instrument: String) -> InstrumentPreset {
        let key = instrument.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch key {
        case "piano", "keyboard", "keys": return .piano
        case "guitar", "electric guitar", "acoustic guitar": return .guitar
        case "bass", "bass guitar", "electric bass", "upright bass", "double bass": return .bass
        case "violin", "fiddle": return .violin
        case "viola": return .viola
        case "cello": return .cello
        case "flute", "piccolo": return .flute
        case "clarinet": return .clarinet
        case "saxophone", "sax", "alto sax", "tenor sax": return .saxophone
        case "trumpet", "cornet": return .trumpet
        case "trombone": return .trombone
        case "french horn", "horn": return .frenchHorn
        case "drums", "drum", "percussion", "drums / percussion", "drum kit": return .drums
        case "voice", "vocals", "singing", "choir": return .voice
        case "ukulele", "uke": return .ukulele
        case "harp": return .harp
        case "other", "custom", "general", "other / custom": return .general
        default:
            return InstrumentPreset.allCases.first { $0.rawValue.lowercased() == key } ?? .general
        }
    }

    /// Preferred fundamental range. A clear tone outside the range still counts.
    var preferredRange: (lo: Float, hi: Float) {
        switch self {
        case .piano: return (80, 2200)
        case .guitar: return (80, 1200)
        case .bass: return (40, 400)
        case .violin: return (190, 3200)
        case .viola: return (130, 2000)
        case .cello: return (65, 1200)
        case .flute: return (250, 2500)
        case .clarinet: return (140, 1800)
        case .saxophone: return (100, 1400)
        case .trumpet: return (145, 1600)
        case .trombone: return (80, 900)
        case .frenchHorn: return (80, 900)
        case .drums: return (40, 800)
        case .voice: return (80, 1100)
        case .ukulele: return (250, 900)
        case .harp: return (60, 2000)
        case .general: return (70, 3200)
        }
    }

    /// Starting mic defaults when this instrument is chosen. Users can still edit them.
    var suggestedSensitivity: Double {
        switch self {
        case .drums: return 7
        case .flute, .violin, .ukulele, .voice: return 6
        case .bass, .trombone, .frenchHorn: return 5
        default: return 5
        }
    }

    var suggestedSpeechStrictness: Double {
        switch self {
        case .voice: return 4
        case .drums: return 5
        case .flute, .clarinet: return 7
        default: return 6
        }
    }

    func applyingDetectionDefaults(to settings: ClassifierSettings) -> ClassifierSettings {
        var next = settings
        next.instrumentPreset = self
        next.sensitivity = suggestedSensitivity
        next.speechStrictness = suggestedSpeechStrictness
        return next
    }

    /// Starting daily practice goal for this instrument. Users can type a different length.
    var defaultMinutes: Int {
        switch self {
        case .piano: return 30
        case .cello, .trumpet: return 25
        case .voice, .ukulele: return 15
        default: return 20
        }
    }
}

enum PracticeGoal {
    static let minimum = 1
    static let maximum = 120

    enum ParseError: Error, Equatable {
        case empty
        case notAWholeNumber
        case tooSmall
        case tooLarge

        var message: String {
            switch self {
            case .empty: return "Enter a practice time in minutes."
            case .notAWholeNumber: return "Use a whole number of minutes."
            case .tooSmall: return "Practice time must be at least \(PracticeGoal.minimum) minute."
            case .tooLarge: return "Practice time can be at most \(PracticeGoal.maximum) minutes."
            }
        }
    }

    static func clamp(_ value: Int) -> Int {
        min(maximum, max(minimum, value))
    }

    static func parse(_ raw: String) -> Result<Int, ParseError> {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure(.empty) }
        if text.contains(".") || text.contains(",") { return .failure(.notAWholeNumber) }
        guard let value = Int(text) else { return .failure(.notAWholeNumber) }
        if value < minimum { return .failure(.tooSmall) }
        if value > maximum { return .failure(.tooLarge) }
        return .success(value)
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

struct CalendarIntegrationSettings: Codable, Equatable {
    var enabled: Bool
    var calendarIdentifier: String
    var calendarTitle: String

    static let `default` = CalendarIntegrationSettings(
        enabled: false,
        calendarIdentifier: "",
        calendarTitle: ""
    )
}

struct CalendarEventDraft: Equatable {
    var title: String
    var notes: String
    var start: Date
    var end: Date

    static func make(
        name: String,
        instrument: String,
        minutes: Double,
        startedAt: Date
    ) -> CalendarEventDraft {
        let rounded = (minutes * 10).rounded() / 10
        let duration = max(60, rounded * 60)
        return CalendarEventDraft(
            title: "Practice: \(name) · \(instrument)",
            notes: "\(name) practiced \(instrument) for \(rounded) minutes.",
            start: startedAt,
            end: startedAt.addingTimeInterval(duration)
        )
    }
}

enum FamilyDisplayHook {
    /// Skylight, Cozi, and FamilyWall do not publish a supported public API.
    /// Posting to Apple or Google Calendar is the supported path; those apps can sync the calendar.
    static let supportedPath = "calendar-sync"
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
