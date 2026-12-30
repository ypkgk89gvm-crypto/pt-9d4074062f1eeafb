import EventKit
import Foundation

protocol SessionCalendarPosting {
    func postFinishedSession(name: String, instrument: String, minutes: Double, startedAt: Date)
}

/// Posts finished practice sessions to a calendar the user picked.
/// Permission is requested only when the integration is turned on.
final class CalendarIntegration: SessionCalendarPosting {
    private let eventStore: EKEventStore
    private let settingsStore: SettingsStore
    private let allowAccess: Bool

    init(settingsStore: SettingsStore, eventStore: EKEventStore = EKEventStore(), allowAccess: Bool = true) {
        self.settingsStore = settingsStore
        self.eventStore = eventStore
        self.allowAccess = allowAccess
    }

    var authorizationStatus: EKAuthorizationStatus {
        EKEventStore.authorizationStatus(for: .event)
    }

    func requestAccess() async -> Bool {
        guard allowAccess else { return false }
        if #available(iOS 17.0, *) {
            return (try? await eventStore.requestFullAccessToEvents()) ?? false
        }
        return await withCheckedContinuation { continuation in
            eventStore.requestAccess(to: .event) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }

    func writableCalendars() -> [(id: String, title: String)] {
        eventStore.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .map { (id: $0.calendarIdentifier, title: $0.title) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func postFinishedSession(name: String, instrument: String, minutes: Double, startedAt: Date) {
        let settings = settingsStore.loadCalendar()
        guard settings.enabled, allowAccess, minutes >= 0.1 else { return }
        let status = authorizationStatus
        let allowed: Bool
        if #available(iOS 17.0, *) {
            allowed = status == .fullAccess || status == .writeOnly
        } else {
            allowed = status == .authorized
        }
        guard allowed else { return }

        let draft = CalendarEventDraft.make(
            name: name,
            instrument: instrument,
            minutes: minutes,
            startedAt: startedAt
        )
        let event = EKEvent(eventStore: eventStore)
        event.title = draft.title
        event.notes = draft.notes
        event.startDate = draft.start
        event.endDate = draft.end
        if let calendar = eventStore.calendar(withIdentifier: settings.calendarIdentifier) {
            event.calendar = calendar
        } else {
            event.calendar = eventStore.defaultCalendarForNewEvents
        }
        try? eventStore.save(event, span: .thisEvent, commit: true)
    }
}
