import CryptoKit
import Foundation

extension CalendarEntry {
    init(_ body: Object) throws {
        eventID = body.text("id")
        title = body.text("summary")
        version = body.text("etag")
        properties = body.object("extendedProperties").object("private").compactMapValues { $0 as? String }
        deleted = body.text("status") == "cancelled"
        busy = body.text("transparency") != "transparent"
        guard eventID.nonempty != nil else { throw CueError("Calendar returned an event without an ID.") }
        if deleted {
            placement = .suggested
            return
        }
        let start = body.object("start")
        let end = body.object("end")
        if let day = start.text("date").nonempty {
            placement = .anytime(day)
        } else if let a = Wire.time(start.text("dateTime")), let b = Wire.time(end.text("dateTime")) {
            placement = Placement(kind: .timed, start: a, end: b)
        } else {
            throw CueError("Invalid Calendar interval for " + title)
        }
        try placement.validate()
    }
}

@MainActor final class CalendarAPI {
    let client: RemoteClient
    let marker: String
    let name: String
    init(_ c: RemoteClient, profile: WorkspaceProfile = .main) {
        client = c
        marker = "Cue managed schedule · app.cueplan.mac" + (profile == .main ? "" : " · " + profile.id)
        name = profile.calendarName
    }

    private func url(_ path: String, _ query: [String: String] = [:]) throws -> URL {
        guard var comps = URLComponents(string: "https://www.googleapis.com/calendar/v3/" + path) else {
            throw CueError("Invalid Calendar request.")
        }
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = comps.url else { throw CueError("Invalid Calendar URL.") }
        return url
    }
    func calendars(grant: Grant? = nil) async throws -> (
        identity: String, names: [String: String], managed: String?
    ) {
        var query = ["maxResults": "250"]
        var names = [String: String]()
        var managed: String?
        var account: String?
        var cursors = Set<String>()
        repeat {
            let page = try await client.request(.google, url("users/me/calendarList", query), testing: grant)
            for item in page.objects("items") {
                let id = item.text("id")
                if item.flag("primary") { account = id }
                if item.text("description") == marker && item.text("accessRole") == "owner" {
                    managed = id
                } else if !id.isEmpty {
                    names[id] = item.text("summary").nonempty ?? id
                }
            }
            query["pageToken"] = page.text("nextPageToken").nonempty
            if let cursor = query["pageToken"], !cursors.insert(cursor).inserted {
                throw CueError("Calendar returned a repeated page.")
            }
        } while query["pageToken"] != nil
        guard let account else { throw CueError("No primary calendar was available. Check Calendar list access.") }
        return (account, names, managed)
    }

    func ensureCalendar() async throws -> String {
        let list = try await calendars()
        if let managed = list.managed { return managed }
        let created = try await client.request(
            .google, url("calendars"), method: "POST",
            body: ["summary": name, "timeZone": Day.cal.timeZone.identifier, "description": marker])
        guard let id = created.text("id").nonempty else {
            throw CueError("Could not verify the new calendar. Refresh before retrying.")
        }
        return id
    }

    func freeBusy(calendars: [String], from: Date, to: Date) async throws -> [Busy] {
        let ids = Set(calendars).sorted()
        guard !ids.isEmpty else { return [] }
        var events = [Busy]()
        for base in stride(from: 0, to: ids.count, by: 50) {
            let chunk = Array(ids[base..<min(ids.count, base + 50)])
            let query: Object = [
                "timeMin": Wire.stamp(from), "timeMax": Wire.stamp(to), "items": chunk.map { ["id": $0] },
            ]
            let response = try await client.request(.google, url("freeBusy"), method: "POST", body: query)
            let result = response.object("calendars")
            for id in chunk {
                guard let cal = result[id] as? Object, cal.objects("errors").isEmpty, cal["busy"] is [Object]
                else {
                    throw CueError("Some calendars have unknown availability. Check access or deselect them.")
                }
                for range in cal.objects("busy") {
                    guard let start = Wire.time(range.text("start")), let end = Wire.time(range.text("end")),
                        end > start
                    else {
                        throw CueError("Could not read a busy interval.")
                    }
                    events.append(
                        Busy(
                            id: "busy-\(id)-\(start.timeIntervalSince1970)",
                            placement: Placement(kind: .timed, start: start, end: end)))
                }
            }
        }
        return events
    }
    private func path(_ calendar: String, _ event: String? = nil) -> String {
        "calendars/" + Wire.segment(calendar) + "/events" + (event.map { "/" + Wire.segment($0) } ?? "")
    }
    func changes(calendar: String, token: String?) async throws -> CalendarPage {
        var query = ["maxResults": "250", "showDeleted": "true"]
        query["syncToken"] = token
        var entries = [CalendarEntry]()
        var cursors = Set<String>()
        do {
            repeat {
                let page = try await client.request(.google, url(path(calendar), query))
                for item in page.objects("items") {
                    if item["recurrence"] != nil { continue }
                    entries.append(try CalendarEntry(item))
                }
                query["pageToken"] = page.text("nextPageToken").nonempty
                if let cursor = query["pageToken"], !cursors.insert(cursor).inserted {
                    throw CueError("Calendar returned a repeated page.")
                }
                if query["pageToken"] == nil {
                    guard let cursor = page.text("nextSyncToken").nonempty else {
                        throw CueError("Incomplete Calendar page. Refresh again.")
                    }
                    return CalendarPage(entries: entries, cursor: cursor, complete: token == nil)
                }
            } while query["pageToken"] != nil
        } catch let e as APIError where e.status == 410 && token != nil {
            return try await changes(calendar: calendar, token: nil)
        }
        throw CueError("Could not read the complete schedule.")
    }

    static func eventID(for blockID: String) -> String {
        "cue" + ContextServer.digest(Data(blockID.utf8))
    }
    func read(_ cal: String, _ id: String) async throws -> Object? {
        do { return try await client.request(.google, url(path(cal, id))) } catch let e as APIError
            where e.status == 404 || e.status == 410
        { return nil }
    }
    func write(_ item: WriteItem) async throws -> CalendarEntry {
        let cal = item.destination
        let heading = item.kind == .heading
        guard
            let block = item.block
                ?? item.day.map({ d in
                    Block(
                        id: "heading-" + d.date, type: .planning, title: d.milestone.title,
                        purpose: d.milestone.integration ?? "",
                        placement: .anytime(d.date), calendarEventId: d.milestone.calendarEventId,
                        eventVersion: d.milestone.eventVersion)
                })
        else { throw CueError("No event payload.") }
        // The operation ID survives an interrupted insert. A later explicit
        // rebooking gets a fresh event ID even if the old one is tombstoned.
        let eventID = block.calendarEventId ?? Self.eventID(for: item.id)
        let existing = try await read(cal, eventID)
        if let existing {
            let external = try CalendarEntry(existing)
            if external.deleted { throw APIError(status: 412, reason: "Event removed. Refresh the plan.") }
            if external.properties.text("cueWrite") == item.id { return external }
            if block.calendarEventId == nil {
                throw APIError(
                    status: 412, reason: "A matching event already exists. Refresh before saving again.")
            }
            if item.kind != .done && external.version != block.eventVersion {
                throw APIError(
                    status: 412, reason: "Another edit was made in Calendar. Choose which placement to keep.")
            }
        } else if block.calendarEventId != nil {
            throw APIError(status: 412, reason: "The event was deleted from Calendar.")
        }
        var result = existing ?? ["id": eventID]
        var extended = result.object("extendedProperties")
        var privateData = extended.object("private")
        privateData["cueWrite"] = item.id
        if let done = block.completedAt { privateData["cueDone"] = Wire.stamp(done) }
        if item.kind != .done {
            privateData["cueRole"] = heading ? "heading" : "block"
            privateData["cueBlock"] = block.id
            privateData["cueType"] = block.type.rawValue
            privateData["cuePurpose"] = String(block.purpose.prefix(220))
            privateData["cueIssues"] = block.issueIDs.joined(separator: ",")
            privateData["cueTarget"] = block.planningTarget?.targetDate
            privateData["cuePlan"] = block.planningTarget?.kind.rawValue
            privateData["cueMilestone"] = item.day?.milestone.projectMilestoneID
            result["summary"] = block.title
            if existing == nil { result["reminders"] = ["useDefault": false] }
            switch block.placement.kind {
            case .date:
                guard let date = block.placement.date else { throw CueError("Missing event date.") }
                result["start"] = ["date": date]
                result["end"] = ["date": Day.plus(date, 1)]
                result["transparency"] = "transparent"
            case .timed:
                guard let range = block.placement.interval else { throw CueError("Invalid time interval.") }
                let zone = Day.cal.timeZone.identifier
                result["start"] = ["dateTime": Wire.stamp(range.start), "timeZone": zone]
                result["end"] = ["dateTime": Wire.stamp(range.end), "timeZone": zone]
                result["transparency"] = "opaque"
            case .suggested: throw CueError("A suggestion cannot be scheduled until placed.")
            }
        }
        extended["private"] = privateData
        result["extendedProperties"] = extended
        if let existing {
            guard let tag = existing.text("etag").nonempty else { throw CueError("Missing event version.") }
            _ = try await client.request(.google, url(path(cal, eventID)), method: "PUT", body: result, etag: tag)
        } else {
            do { _ = try await client.request(.google, url(path(cal)), method: "POST", body: result) } catch let
                error as APIError where error.status == 409
            {
                // Reconcile an earlier insert with the read-back below.
            }
        }
        guard let saved = try await read(cal, eventID) else {
            throw CueError("The Calendar write could not be verified.")
        }
        let verified = try CalendarEntry(saved)
        guard verified.properties.text("cueWrite") == item.id, !verified.deleted, verified.version.nonempty != nil
        else {
            throw APIError(status: 412, reason: "Calendar changed during verification. Refresh the plan.")
        }
        return verified
    }
}
