import EventKit
import Foundation

/// Opt-in alternative for Macs already signed in to Calendar. EventKit's
/// read-back confirms the local calendar store, not upstream CalDAV delivery.
@MainActor final class SystemCalendar {
    static let account = "macOS Calendar"
    let name: String
    init(profile: WorkspaceProfile = .main) { name = profile.calendarName }
    lazy var store = EKEventStore()
    static var hasPermission: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    var authorized: Bool { Self.hasPermission }

    func authorize() async throws {
        if !authorized {
            guard try await store.requestFullAccessToEvents() else {
                throw CueError("To use Mac calendars, allow full Calendar access in Privacy & Security.")
            }
        }
    }
    private func check() throws {
        guard authorized else { throw CueError("Mac calendar access is unavailable. Reconnect in Settings.") }
    }
    func options() throws -> (names: [String: String], sources: [String: String], existing: [String: String]) {
        try check()
        var names = [String: String]()
        var sources = [String: String]()
        var existing = [String: String]()
        for calendar in store.calendars(for: .event) {
            guard let source = calendar.source else { continue }
            let label = "\(source.title)  ·  \(calendar.title)"
            if calendar.title == name && calendar.allowsContentModifications {
                existing[calendar.calendarIdentifier] = label
            } else {
                names[calendar.calendarIdentifier] = label
            }
            if calendar.allowsContentModifications { sources[source.sourceIdentifier] = source.title }
        }
        return (names, sources, existing)
    }
    func destination(_ sourceID: String) throws -> String {
        try check()
        guard let source = store.sources.first(where: { $0.sourceIdentifier == sourceID }) else {
            throw CueError("Choose a calendar account.")
        }
        if let existing = store.calendars(for: .event).first(where: {
            $0.source.sourceIdentifier == sourceID && $0.title == name && $0.allowsContentModifications
        }) {
            return existing.calendarIdentifier
        }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = source
        calendar.title = name
        do { try store.saveCalendar(calendar, commit: true) } catch {
            throw CueError(
                "This account could not create a calendar. Create a calendar with the workspace’s Cue name in that account, then refresh."
            )
        }
        return calendar.calendarIdentifier
    }
    private func calendar(_ id: String) throws -> EKCalendar {
        try check()
        guard let calendar = store.calendar(withIdentifier: id) else {
            throw CueError("A selected Mac calendar is missing. Check Settings.")
        }
        return calendar
    }
    private func events(_ calendars: [EKCalendar], _ from: Date, _ to: Date) -> [EKEvent] {
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: calendars)
        return store.events(matching: predicate)
    }
    func busy(_ selections: [String], from: Date, to: Date) throws -> [Busy] {
        guard !selections.isEmpty else { return [] }
        let list = try selections.map { try calendar($0) }
        return events(list, from, to).compactMap { event in
            guard event.status != .canceled, event.availability != .free,
                let start = event.startDate, let end = event.endDate, start < to, end > from, end > start
            else { return nil }
            return Busy(
                id: "system-\(event.calendarItemIdentifier)-\(start.timeIntervalSince1970)",
                placement: Placement(kind: .timed, start: start, end: end))
        }
    }
    private func version(_ event: EKEvent) -> String {
        let stamp = event.lastModifiedDate?.timeIntervalSince1970 ?? 0
        let components = [
            event.calendarItemIdentifier, event.title ?? "", String(event.isAllDay),
            Wire.stamp(event.startDate), Wire.stamp(event.endDate), String(stamp),
        ]
        return ContextServer.digest(Data(components.joined(separator: "\n").utf8))
    }
    private func metadata(_ event: EKEvent) -> [String: String] {
        guard let url = event.url, url.scheme == "cue", url.host == "record",
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return [:] }
        var result = [String: String]()
        for item in items
        where [
            "cueWrite", "cueBlock", "cueDone", "cueRole", "cueType", "cuePlan", "cueTarget", "cueIssues",
            "cueMilestone",
        ].contains(item.name) { result[item.name] = item.value }
        return result
    }
    func entry(_ event: EKEvent) throws -> CalendarEntry {
        let placement: Placement =
            event.isAllDay
            ? .anytime(Day.key(event.startDate))
            : Placement(kind: .timed, start: event.startDate, end: event.endDate)
        try placement.validate()
        return CalendarEntry(
            eventID: event.calendarItemIdentifier, version: version(event),
            title: event.title ?? "Untitled", placement: placement, properties: metadata(event),
            deleted: event.status == .canceled, busy: event.availability != .free)
    }
    func record(_ eventID: String, calendarID: String) throws -> CalendarEntry? {
        try check()
        guard let event = store.calendarItem(withIdentifier: eventID) as? EKEvent,
            event.calendar.calendarIdentifier == calendarID
        else { return nil }
        return try entry(event)
    }
    func changes(_ id: String, workspace: Workspace, selected: String) throws -> CalendarPage {
        let cal = try calendar(id)
        var rows = [String: CalendarEntry]()
        let today = Day.key(Date())
        let days = Set([today, selected])
        for d in days {
            for event in events([cal], Day.date(Day.plus(d, -45)), Day.date(Day.plus(d, 90)))
            where !event.hasRecurrenceRules {
                rows[event.calendarItemIdentifier] = try entry(event)
            }
        }
        let existing = Set(
            workspace.blocks.values.compactMap(\.calendarEventId)
                + workspace.days.values.compactMap(\.milestone.calendarEventId))
        for eventID in existing where rows[eventID] == nil {
            if let old = try record(eventID, calendarID: id) { rows[eventID] = old }
        }
        return CalendarPage(entries: Array(rows.values), cursor: "eventkit", complete: true)
    }
    func write(_ item: WriteItem) throws -> CalendarEntry {
        let cal = try calendar(item.destination)
        guard cal.allowsContentModifications else { throw CueError("Cue needs a writable calendar.") }
        guard
            let block = item.block
                ?? item.day.map({ day in
                    Block(
                        id: "heading-" + day.date, type: .planning, title: day.milestone.title, purpose: "",
                        placement: .anytime(day.date), calendarEventId: day.milestone.calendarEventId,
                        eventVersion: day.milestone.eventVersion)
                })
        else { throw CueError("Missing Calendar change.") }
        let event: EKEvent
        if let id = block.calendarEventId {
            guard let old = store.calendarItem(withIdentifier: id) as? EKEvent,
                old.calendar.calendarIdentifier == item.destination
            else {
                throw APIError(status: 412, reason: "Calendar no longer contains this event.")
            }
            if metadata(old)["cueWrite"] == item.id { return try entry(old) }
            guard item.kind == .done || version(old) == block.eventVersion else {
                throw APIError(status: 412, reason: "This calendar event changed. Choose which placement to keep.")
            }
            event = old
        } else {
            if let found = events([cal], Day.date(Day.plus(block.day, -2)), Day.date(Day.plus(block.day, 3)))
                .first(where: { metadata($0)["cueWrite"] == item.id })
            {
                return try entry(found)
            }
            if item.attempts > 1,
                let found = events([cal], Day.date(Day.plus(block.day, -365)), Day.date(Day.plus(block.day, 365)))
                    .first(where: { metadata($0)["cueBlock"] == block.id })
            {
                return try entry(found)
            }
            event = EKEvent(eventStore: store)
            event.calendar = cal
        }
        if item.kind != .done {
            event.title = block.title
            if let span = block.placement.interval {
                event.isAllDay = false
                event.startDate = span.start
                event.endDate = span.end
                if cal.supportedEventAvailabilities.contains(.busy) { event.availability = .busy }
            } else if let date = block.placement.date {
                event.isAllDay = true
                event.startDate = Day.date(date)
                event.endDate = Day.date(Day.plus(date, 1))
                if cal.supportedEventAvailabilities.contains(.free) { event.availability = .free }
            } else {
                throw CueError("Choose a placement before saving.")
            }
        }
        var tags = metadata(event)
        tags["cueWrite"] = item.id
        tags["cueRole"] = item.kind == .heading ? "heading" : "block"
        tags["cueBlock"] = block.id
        tags["cueType"] = block.type.rawValue
        tags["cueTarget"] = block.planningTarget?.targetDate
        tags["cuePlan"] = block.planningTarget?.kind.rawValue
        tags["cueDone"] = block.completedAt.map(Wire.stamp)
        tags["cueIssues"] = block.issueIDs.isEmpty ? nil : block.issueIDs.joined(separator: ",")
        tags["cueMilestone"] = item.day?.milestone.projectMilestoneID
        if event.url == nil || event.url?.scheme == "cue" {
            var url = URLComponents()
            url.scheme = "cue"
            url.host = "record"
            url.queryItems = tags.keys.sorted().map { URLQueryItem(name: $0, value: tags[$0]) }
            event.url = url.url
        } else if item.kind == .done {
            let note = "Completed in Cue · " + (tags["cueDone"] ?? "")
            if !(event.notes ?? "").contains(note) {
                event.notes = [event.notes, note].compactMap { $0 }.joined(separator: "\n")
            }
        }
        try store.save(event, span: .thisEvent, commit: true)
        guard let result = try record(event.calendarItemIdentifier, calendarID: item.destination) else {
            throw CueError("Mac Calendar could not read the saved event.")
        }
        return result
    }
}
