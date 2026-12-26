import AppKit
import EventKit
import Foundation

struct UpcomingMeeting: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let joinURL: URL?
    let joinLabel: String // "Join Zoom", "Join Meet", "Join Teams", "Join Call"

    var minutesUntilStart: Int {
        Int(ceil(startDate.timeIntervalSinceNow / 60.0))
    }

    var startTimeText: String {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f.string(from: startDate)
    }

    var relativeSubtitle: String {
        let mins = minutesUntilStart
        if mins <= 0 {
            return "Starting now · \(startTimeText)"
        }
        return "Starts in \(mins) min · \(startTimeText)"
    }
}

@MainActor
@Observable
final class CalendarService {
    var nextMeeting: UpcomingMeeting? = nil
    var authorizationGranted: Bool = false

    @ObservationIgnored var onMeetingSoon: ((UpcomingMeeting) -> Void)?
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var notifiedEventIDs: Set<String> = []
    @ObservationIgnored private var pollTimer: Timer?

    init() {
        checkAuthorization()
        if authorizationGranted {
            refreshUpcoming()
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshUpcoming()
            }
        }
    }

    func checkAuthorization() {
        let status = EKEventStore.authorizationStatus(for: .event)
        authorizationGranted = (status == .fullAccess)
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.authorizationGranted = granted
                if granted {
                    self.refreshUpcoming()
                }
            }
        }
    }

    func refreshUpcoming() {
        checkAuthorization()
        guard authorizationGranted else {
            nextMeeting = nil
            return
        }

        let now = Date()
        let windowEnd = now.addingTimeInterval(12 * 3600)
        let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-5 * 60), end: windowEnd, calendars: nil)
        let events = store.events(matching: pred)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }

        guard let first = events.first else {
            nextMeeting = nil
            return
        }

        let (url, label) = Self.extractMeetingLink(from: first)
        let meeting = UpcomingMeeting(
            id: first.eventIdentifier ?? "\(first.title ?? "evt")-\(first.startDate.timeIntervalSince1970)",
            title: first.title ?? "Upcoming Meeting",
            startDate: first.startDate,
            endDate: first.endDate,
            joinURL: url,
            joinLabel: label
        )
        nextMeeting = meeting

        // Trigger adorable Notch Meeting Card at <= 5 minutes before start!
        let mins = meeting.minutesUntilStart
        if mins <= 5 && mins >= -1 && !notifiedEventIDs.contains(meeting.id) {
            notifiedEventIDs.insert(meeting.id)
            onMeetingSoon?(meeting)
        }
    }

    func openMeeting(_ meeting: UpcomingMeeting) {
        if let url = meeting.joinURL {
            NSWorkspace.shared.open(url)
        } else if let calURL = URL(string: "ical://") {
            NSWorkspace.shared.open(calURL)
        }
    }

    private nonisolated static func extractMeetingLink(from event: EKEvent) -> (URL?, String) {
        let candidates = [event.url?.absoluteString, event.location, event.notes]
            .compactMap { $0 }
            .joined(separator: " ")

        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return (event.url, "Open Event")
        }
        let range = NSRange(candidates.startIndex..., in: candidates)
        let matches = detector.matches(in: candidates, options: [], range: range)

        for match in matches {
            guard let url = match.url else { continue }
            let host = (url.host ?? "").lowercased()
            if host.contains("zoom.us") { return (url, "Join Zoom") }
            if host.contains("meet.google.com") { return (url, "Join Meet") }
            if host.contains("teams.microsoft.com") || host.contains("teams.live.com") { return (url, "Join Teams") }
            if host.contains("facetime.apple.com") { return (url, "Join FaceTime") }
            if host.contains("discord.gg") || host.contains("discord.com") { return (url, "Join Discord") }
            if host.contains("whereby.com") || host.contains("cal.com") || host.contains("huddle") {
                return (url, "Join Call")
            }
        }

        if let direct = event.url {
            return (direct, "Open Link")
        }
        return (nil, "Open Calendar")
    }
}
