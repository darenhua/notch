import Foundation

extension Dictionary where Key == String, Value == String {
    func text(_ key: String) -> String { self[key] ?? "" }
}

struct CalendarEntry {
    var eventID: String
    var version: String
    var title: String
    var placement: Placement
    var properties: [String: String]
    var deleted: Bool
    var busy: Bool
    static func removed(_ id: String) -> Self {
        Self(
            eventID: id, version: "", title: "", placement: .suggested, properties: [:], deleted: true, busy: false
        )
    }
    var importedID: String { "calendar-" + eventID }
    var isHeading: Bool { properties.text("cueRole") == "heading" }
    func block(previous: Block?) -> Block {
        let day = placement.day ?? ""
        let localID = previous?.id ?? properties.text("cueBlock").nonempty ?? importedID
        var block =
            previous
            ?? Block(
                id: localID, type: WorkType(rawValue: properties.text("cueType")) ?? .execution,
                title: title.nonempty ?? "Untitled block", purpose: properties.text("cuePurpose"))
        block.title = title.nonempty ?? block.title
        block.placement = placement
        block.calendarEventId = eventID
        block.eventVersion = version
        if let dt = placement.interval { block.minutes = max(1, Int(dt.duration / 60)) }
        if let completed = Wire.time(properties.text("cueDone")) { block.completedAt = completed }
        if let ids = properties.text("cueIssues").nonempty {
            block.issueIDs = ids.components(separatedBy: ",")
        }
        if block.type == .planning {
            block.planningTarget = PlanningTarget(
                kind: TargetKind(rawValue: properties.text("cuePlan")) ?? .day,
                targetDate: properties.text("cueTarget").nonempty ?? day)
        }
        return block
    }
}
struct CalendarPage {
    var entries: [CalendarEntry]
    var cursor: String
    var complete: Bool
}

extension Workspace {
    mutating func importProject(_ result: ProjectData) {
        var map = [String: String]()
        for i in issues.values { if let rid = i.remoteID { map[rid] = i.id } }
        for operation in journal where operation.kind == .issue && operation.status != .verified {
            if let remote = operation.remoteID, let local = operation.issue?.id { map[remote] = local }
        }
        for var i in result.issues {
            i.id = map[i.id] ?? i.id
            i.blockedBy = i.blockedBy.map { map[$0] ?? $0 }
            if i.version == nil, let saved = issues[i.id] { i.detail = saved.detail }
            if !preferences.projectProvider.supportsDependencies, let saved = issues[i.id] {
                i.blockedBy = saved.blockedBy
            }
            if !preferences.projectProvider.supportsOwners, let saved = issues[i.id] {
                i.owner = saved.owner
            }
            issues[i.id] = i
        }
        let live = Set(result.issues.compactMap(\.remoteID))
        for (key, i) in issues where i.remoteID.map({ !live.contains($0) }) == true {
            issues[key]?.status = "No longer in project"
        }
        for linked in result.milestones {
            let linkedID = linked.milestone.projectMilestoneID
            if movedHeadings?.keys.contains(where: { draftDays[$0]?.milestone.projectMilestoneID == linkedID })
                == true
            {
                continue
            }
            let existing = days.values.first { $0.milestone.projectMilestoneID == linkedID }
            if let prior = existing, prior.date != linked.date {
                if prior.milestone.calendarEventId != nil || draftDays[prior.date] != nil {
                    headingConflicts[prior.date] = linked.date
                    days[prior.date]?.milestone.projectVersion = linked.milestone.projectVersion
                    continue
                }
                days[prior.date]?.milestone = Milestone()
            }
            var current = days[linked.date] ?? .empty(linked.date)
            if let id = current.milestone.projectMilestoneID, id != linkedID { continue }
            let old = current.milestone
            current.milestone = linked.milestone
            current.milestone.calendarEventId = old.calendarEventId
            current.milestone.eventVersion = old.eventVersion
            days[linked.date] = current
        }
        projectSync = Date()
    }
}

extension Workspace {
    mutating func importCalendar(_ page: CalendarPage) {
        let known = Set(page.entries.map(\.eventID))
        let mapped = blocks.values.reduce(into: [String: Block]()) { dict, b in
            if let id = b.calendarEventId { dict[id] = b }
        }
        var pending = page.entries
        if page.complete {
            for id in mapped.keys where !known.contains(id) {
                pending.append(.removed(id))
            }
            for d in days.values where d.milestone.calendarEventId.map({ !known.contains($0) }) == true {
                days[d.date]?.milestone.calendarEventId = nil
                days[d.date]?.milestone.eventVersion = nil
            }
        }
        for event in pending {
            let previousDay = days.values.first { $0.milestone.calendarEventId == event.eventID }
            if event.isHeading || previousDay != nil {
                if event.deleted {
                    if let old = previousDay {
                        days[old.date]?.milestone.calendarEventId = nil
                        days[old.date]?.milestone.eventVersion = nil
                    }
                } else if let date = event.placement.day {
                    var d = dayForSync(date)
                    let old = previousDay?.milestone
                    if let old = previousDay, old.date != date {
                        days[old.date]?.milestone = Milestone()
                        if old.milestone.projectMilestoneID != nil { headingConflicts[date] = old.date }
                    }
                    d.milestone = old ?? d.milestone
                    d.milestone.title = event.title
                    d.milestone.calendarEventId = event.eventID
                    d.milestone.eventVersion = event.version
                    if let milestone = event.properties.text("cueMilestone").nonempty {
                        d.milestone.projectMilestoneID = milestone
                    }
                    days[date] = d
                }
                continue
            }
            let prior = mapped[event.eventID]
            if event.deleted && prior == nil { continue }
            let identifier = prior?.id ?? event.properties.text("cueBlock").nonempty ?? event.importedID
            if let owned = blocks[identifier], owned.calendarEventId != nil, owned.calendarEventId != event.eventID
            {
                // A copied Calendar event must not replace its source block.
                if !event.deleted {
                    var copy = event.block(previous: nil)
                    copy.id = event.importedID
                    blocks[copy.id] = copy
                }
                continue
            }
            let fresh: Block? = event.deleted ? nil : event.block(previous: prior)
            if event.deleted && drafts[identifier] == nil, var old = prior, !old.isDone {
                // Retain notes and issue links without recreating a booking.
                old.sourceDate = old.day
                old.placement = .suggested
                old.calendarEventId = nil
                old.eventVersion = nil
                drafts[identifier] = old
            } else if let local = drafts[identifier], prior?.placement != fresh?.placement,
                event.deleted || (local.placement != prior?.placement && local.placement != fresh?.placement)
            {
                conflicts[identifier] = Conflict(local: local, external: fresh)
            } else if let fresh, var local = drafts[identifier] {
                if local.title == prior?.title { local.title = fresh.title }
                if local.placement == prior?.placement { local.placement = fresh.placement }
                local.eventVersion = fresh.eventVersion
                local.calendarEventId = fresh.calendarEventId
                drafts[identifier] = local
            }
            blocks[identifier] = fresh
        }
        syncToken = page.cursor
        calendarSync = Date()
    }
    private func dayForSync(_ d: String) -> DayPlan { days[d] ?? .empty(d) }
}
