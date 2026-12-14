import Foundation

struct Review: Identifiable {
    let id = UUID().uuidString
    let revision: Int
    let target: PlanningTarget
    let days: [DayPlan]
    let blocks: [Block]
    let issues: [Issue]
    let previous: [String: Block]
    let origin: Block?
    let timeZone: String
    let calendar: String
    let project: String
    let team: String
    var count: Int { days.count + blocks.count + issues.count }
    var command: Confirmation {
        Confirmation(
            requestId: id, baseRevision: revision, timeZone: timeZone,
            calendarChanges: blocks.map {
                CalendarChange(
                    blockId: $0.id, calendarEventId: $0.calendarEventId,
                    expectedVersion: $0.eventVersion, placement: $0.placement)
            },
            projectChanges: issues)
    }
}

extension Workspace {
    func forReview(_ target: PlanningTarget, origin: Block? = nil) -> Review {
        let scope = Set(target.kind == .week ? Day.week(target.targetDate) : [target.targetDate])
        let weekly = target.kind == .week
        let selectedDays = draftDays.values.compactMap { item -> DayPlan? in
            guard scope.contains(item.date) else { return nil }
            if !weekly && weeklyDays?.contains(item.date) == true {
                var prior = days[item.date] ?? .empty(item.date)
                guard prior.picked != item.picked else { return nil }
                prior.selected = item.selected
                return prior
            }
            return item
        }.sorted { $0.date < $1.date }
        let chosen = drafts.values.filter { block in
            block.placement.kind != .suggested
                && (scope.contains(block.day) || scope.contains(blocks[block.id]?.day ?? block.sourceDate ?? ""))
        }.sorted(by: Self.byTime)
        let issues = draftIssues.values.filter { issue in
            guard weekly || dailyIssues?.contains(issue.id) == true else { return false }
            return issue.milestoneDate.map(scope.contains) == true
                || chosen.contains { $0.issueIDs.contains(issue.id) }
        }.sorted { ($0.milestoneDate ?? "", $0.title) < ($1.milestoneDate ?? "", $1.title) }
        return Review(
            revision: revision, target: target, days: selectedDays, blocks: chosen,
            issues: issues, previous: blocks, origin: origin, timeZone: Day.cal.timeZone.identifier,
            calendar: preferences.calendar, project: preferences.project, team: preferences.team)
    }

    static func validateIssues(_ issues: [String: Issue]) throws {
        var path = Set<String>()
        var finished = Set<String>()
        func visit(_ id: String) throws {
            if finished.contains(id) { return }
            guard let item = issues[id] else {
                throw CueError("A linked dependency is missing. Refresh the project.")
            }
            guard path.insert(id).inserted else {
                throw CueError("Circular dependency at \(item.title). Change a blocker.")
            }
            guard item.title.nonempty != nil else { throw CueError("Give the issue a title.") }
            for dep in item.blockedBy { try visit(dep) }
            path.remove(id)
            finished.insert(id)
        }
        for id in issues.keys { try visit(id) }
    }

    func validate(_ review: Review) throws {
        guard review.revision == revision, review.calendar == preferences.calendar,
            review.project == preferences.project,
            review.team == preferences.team, review.timeZone == Day.cal.timeZone.identifier
        else { throw CueError("This plan changed. Review the latest version.") }
        let addresses = Set(
            review.target.kind == .week ? Day.week(review.target.targetDate) : [review.target.targetDate])
        guard !headingConflicts.keys.contains(where: addresses.contains) else {
            throw CueError("Resolve the milestone date in Week before confirming.")
        }
        if pendingPlans.values.contains(where: { $0.planningTarget == review.target }) {
            throw CueError(
                "This plan is still saving. Resolve the outstanding items in Sync before confirming again.")
        }
        if preferences.projectProvider.requiresTeam && !preferences.project.isEmpty && preferences.team.isEmpty
            && review.issues.contains(where: { $0.remoteID == nil })
        {
            throw CueError("Choose a Linear team in Settings before creating issues.")
        }
        if journal.contains(where: { op in
            guard op.status != .verified else { return false }
            return review.days.contains(where: { $0.date == op.day?.date })
                || review.issues.contains(where: { $0.id == op.issue?.id })
        }) {
            throw CueError("A previous change to this milestone or issue is still pending. Check Sync.")
        }
        var proposed = blocks
        for item in journal where item.kind == .event && item.status != .verified {
            if let block = item.block { proposed[block.id] = block }
        }
        for b in review.blocks {
            try b.validate()
            if conflicts[b.id] != nil { throw CueError("Choose a placement for \(b.title) first.") }
            guard b.eventVersion == blocks[b.id]?.eventVersion else {
                throw CueError("Calendar changed. Refresh \(b.title).")
            }
            if journal.contains(where: { $0.block?.id == b.id && $0.status != .verified }) {
                throw CueError("A previous update for \(b.title) is still pending. Check Sync.")
            }
            proposed[b.id] = b
        }
        for b in review.blocks where b.placement.kind == .timed && b.placement != blocks[b.id]?.placement {
            if let morning = morning(b.day),
                b.placement.overlaps(morning.placement) && b.day != review.target.targetDate
            {
                throw CueError("Leave 9–10 free for planning, or change your planning days in Settings.")
            }
            if let other = proposed.values.first(where: {
                $0.id != b.id && b.placement.overlaps($0.placement) && !$0.isDone
            }) {
                throw CueError("\(b.title) overlaps \(other.title). Move one before confirming.")
            }
            if busy.contains(where: { $0.placement.overlaps(b.placement) }) {
                throw CueError("\(b.title) overlaps a meeting. Choose another time.")
            }
        }
        for d in review.days {
            guard Day.parse(d.date) != nil, !d.types.isEmpty, Set(d.types).count == d.types.count else {
                throw CueError("Check the date and day types.")
            }
            if d.milestone.title.clean.isEmpty && !(days[d.date]?.milestone.title ?? "").isEmpty {
                throw CueError("Rename the existing milestone instead of clearing its title.")
            }
        }
        var approvedIssues = issues
        for issue in review.issues { approvedIssues[issue.id] = issue }
        try Self.validateIssues(approvedIssues)
        for d in review.days where !d.picked.allSatisfy({ approvedIssues[$0] != nil }) {
            throw CueError("Confirm the selected tickets in Week first.")
        }
        for b in review.blocks where !b.issueIDs.allSatisfy({ approvedIssues[$0] != nil }) {
            throw CueError("Confirm the linked tickets in Week before scheduling \(b.title).")
        }
    }

    mutating func approve(_ review: Review, at now: Date) throws {
        try validate(review)
        let p = preferences
        let id = review.id
        let weekly = review.target.kind == .week
        let day = review.target.targetDate
        var todo: [WriteItem] = []
        for d in review.days {
            let old = days[d.date]?.milestone
            days[d.date] = d
            if weekly || weeklyDays?.contains(d.date) != true {
                draftDays.removeValue(forKey: d.date)
                weeklyDays?.remove(d.date)
            }
            let moved = weekly && movedHeadings?[d.date] != nil
            let needsCalendar = weekly && !p.calendar.isEmpty && d.milestone.calendarEventId == nil
            let needsProject =
                p.projectProvider.supportsMilestones && !p.project.isEmpty && weekly
                && d.milestone.projectMilestoneID == nil
            guard d.milestone.title.nonempty != nil, d.milestone != old || moved || needsCalendar || needsProject
            else { continue }
            if p.projectProvider.supportsMilestones && !p.project.isEmpty && weekly
                && (moved || needsProject || d.milestone != old)
            {
                todo.append(
                    WriteItem(
                        batch: id, kind: .milestone, account: p.projectAccount, destination: p.project,
                        day: d, remoteID: d.milestone.projectMilestoneID ?? UUID().uuidString))
            }
            if !p.calendar.isEmpty && (moved || needsCalendar || d.milestone != old) {
                todo.append(
                    WriteItem(
                        batch: id, kind: .heading, account: p.calendarAccount, destination: p.calendar, day: d)
                )
            }
        }
        for d in review.days where weekly {
            if let old = movedHeadings?[d.date], old != d.date { days[old]?.milestone = Milestone() }
            movedHeadings?[d.date] = nil
        }
        if !p.project.isEmpty {
            for issue in review.issues {
                todo.append(
                    WriteItem(
                        batch: id, kind: .issue, account: p.projectAccount, destination: p.project,
                        issue: issue, remoteID: issue.remoteID ?? UUID().uuidString, team: p.team,
                        removeOwner: issue.owner.isEmpty && issues[issue.id]?.owner.nonempty != nil))
            }
            for issue in review.issues {
                for dep in issue.blockedBy
                where p.projectProvider.supportsDependencies && !(issues[issue.id]?.blockedBy ?? []).contains(dep)
                {
                    todo.append(
                        WriteItem(
                            batch: id, kind: .relation, account: p.projectAccount, destination: p.project,
                            issue: issue, dependency: dep, remoteID: UUID().uuidString))
                }
            }
        }
        for issue in review.issues {
            issues[issue.id] = issue
            draftIssues.removeValue(forKey: issue.id)
            dailyIssues?.remove(issue.id)
        }
        for b in review.blocks {
            drafts.removeValue(forKey: b.id)
            if p.calendar.isEmpty {
                guard b.calendarEventId == nil else {
                    throw CueError("Reconnect the calendar for \(b.title) before moving it.")
                }
                blocks[b.id] = b
            } else {
                todo.append(
                    WriteItem(
                        batch: id, kind: .event, account: p.calendarAccount, destination: p.calendar, block: b)
                )
            }
        }
        if weekly {
            weeks[Day.monday(day), default: .init()].approved = true
        } else {
            // Preparing a future date never consumes its morning review.
            days[day, default: .empty(day)].confirmed = (day == Day.key(now) && now >= Day.at(day, 9))
        }
        if let origin = review.origin, !origin.isMorning, !origin.isDone, origin.type == .planning {
            var completed = origin
            completed.completedAt = now
            if origin.calendarEventId != nil {
                todo.append(
                    WriteItem(
                        batch: id, kind: .done, account: p.calendarAccount, destination: p.calendar,
                        block: completed
                    ))
            } else if todo.isEmpty {
                blocks[origin.id] = completed
            }
        }
        // Bind the planning occurrence to the entire batch, even across a quit.
        let occurrence =
            review.origin ?? (!weekly && day == Day.key(now) && now >= Day.at(day, 9) ? morning(day) : nil)
        if let occurrence, occurrence.type == .planning {
            if todo.isEmpty {
                if occurrence.isMorning { morningDone.insert(occurrence.day) }
            } else {
                pendingPlans[id] = occurrence
            }
        }
        for i in todo.indices {
            todo[i].adapter = todo[i].isCalendar ? p.calendarProvider : p.projectProvider
        }
        journal += todo
        revision += 1
    }

    mutating func finishBatch(_ batch: String, at now: Date) {
        guard !journal.contains(where: { $0.batch == batch && $0.status != .verified }),
            var item = pendingPlans.removeValue(forKey: batch)
        else { return }
        if item.isMorning {
            morningDone.insert(item.day)
        } else {
            item.completedAt = now
            blocks[item.id]?.completedAt = now
        }
    }

    mutating func finish(_ block: Block, at now: Date) throws {
        guard var b = blocks[block.id], !b.isDone else { return }
        guard b.type != .planning else { throw CueError("Confirm the plan to complete this block.") }
        if b.type == .research && !editions.contains(where: { $0.blockID == b.id && $0.week == Day.weekID(b.day) })
        {
            throw CueError("Review your reflection before completing the research block.")
        }
        if b.type == .research,
            let edition = editions.first(where: { $0.blockID == b.id && $0.week == Day.weekID(b.day) }),
            let destination = edition.publication
        {
            queueReport(edition, to: destination)
        }
        b.completedAt = now
        blocks[b.id] = b
        drafts[b.id]?.completedAt = now
        if b.calendarEventId != nil {
            journal.append(
                WriteItem(
                    batch: UUID().uuidString, kind: .done, account: preferences.calendarAccount,
                    destination: preferences.calendar, block: b, adapter: preferences.calendarProvider))
        }
        revision += 1
    }

    func suggestions(_ date: String) -> [Block] {
        let d = day(date)
        let existing = work(date)
        guard existing.count < 3 else { return [] }
        var result: [Block] = []
        let goal = d.milestone.title.nonempty ?? weeks[Day.monday(date)]?.direction.nonempty
        let candidateIDs =
            d.picked
            + tickets.values.filter { $0.milestoneDate == date && !d.picked.contains($0.id) }
            .sorted { $0.label < $1.label }.map(\.id)
        for id in candidateIDs {
            guard let issue = tickets[id], !issue.closed,
                issue.blockedBy.allSatisfy({ tickets[$0]?.closed == true || d.picked.contains($0) }),
                !existing.contains(where: { $0.issueIDs.contains(id) })
            else { continue }
            result.append(
                Block(
                    type: .execution, title: issue.title, purpose: issue.detail.nonempty ?? goal ?? issue.title,
                    issueIDs: [id], sourceDate: date))
        }
        if Day.index(date) == 1 && !existing.contains(where: { $0.planningTarget?.kind == .week }) {
            result.append(
                Block(
                    type: .planning, title: "Plan the week", purpose: "Work backward from Saturday’s deliverable.",
                    planningTarget: .init(kind: .week, targetDate: date), sourceDate: date))
        }
        if let goal, existing.count + result.count == 2, !d.picked.isEmpty {
            result.append(
                Block(
                    type: .execution, title: "Test the whole flow",
                    purpose: "Check the finished work against “\(goal)”.", issueIDs: d.picked,
                    sourceDate: date))
        }
        if let goal {
            let ideas: [(WorkType, String, String)]
            if d.types.first == .research || candidateIDs.isEmpty && d.milestone.title.isEmpty {
                ideas = [
                    (.research, "Try the smallest experiment", "What is the quickest way to test “\(goal)”?"),
                    (.research, "Check the riskiest assumption", "What would change your mind about “\(goal)”?"),
                    (.research, "Review the evidence", "What should someone be able to do by Saturday?"),
                ]
            } else {
                ideas = [
                    (.execution, "Build the first pass", goal),
                    (.execution, "Test the whole flow", "Verify “\(goal)” from beginning to end."),
                    (.execution, "Check the result", "Record what works and what still blocks “\(goal)”."),
                ]
            }
            for (type, title, purpose) in ideas where !existing.contains(where: { $0.title == title }) {
                result.append(
                    Block(
                        type: type, title: title, purpose: purpose, question: type == .research ? purpose : nil,
                        sourceDate: date))
            }
        }
        return result.prefix(max(0, 3 - existing.count)).enumerated().map { index, item in
            var b = item
            b.rank = index
            return b
        }
    }
}
