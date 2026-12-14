import Foundation

/// A single main-actor coordinator serializes provider reconciliation and
/// accepted batches. Network waits suspend without blocking the resident UI.
@MainActor final class SyncEngine {
    unowned let model: Planner
    let adapters: Adapters
    let connections: Connections
    var canWrite: () -> Bool = { true }
    private var active = false
    private var requested = false
    private var requestedRefresh = false
    private var fullRefresh = false
    private var nextPoll = Date.distantPast
    private var nextProject = Date.distantPast
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(_ model: Planner, client: RemoteClient, adapters choices: Adapters? = nil) {
        self.model = model
        let selected = choices ?? Adapters.standard(client)
        self.adapters = selected
        connections = Connections(model, client: client, adapters: selected)
    }
    var isBusy: Bool { active || model.connecting != nil }
    func start() {
        let m = model
        connections.sync = { [weak self] in self?.request(refresh: true, full: true) }
        connections.syncing = { [weak self] in self?.active ?? true }
        connections.start()
        m.onRetry = { [weak self] id in self?.retry(id) }
        m.onSync = { [weak self] in self?.request(refresh: true, full: true) }
        m.loadContext = { [weak self] in await self?.prepareContext() }
        request(refresh: true, full: true)
    }

    func expanded() {
        guard !active, !model.accountsReady.isEmpty else { return }
        let now = Date()
        let needsIssues =
            model.projectReady
            && now.timeIntervalSince(model.data.projectSync ?? .distantPast) > 45
        if needsIssues || now >= nextPoll { request(refresh: true, full: needsIssues) }
    }
    private func prepareContext() async {
        guard !model.accountsReady.isEmpty else { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
            request(refresh: true, full: true)
        }
    }
    func tick() {
        guard !model.accountsReady.isEmpty && !active else { return }
        if Date() >= nextPoll {
            request(refresh: true)
        } else if model.unresolved.contains(where: {
            $0.status == .failed && model.accountsReady.contains($0.provider)
                && ($0.retryAfter ?? .distantFuture) <= Date() && ready($0, model.data)
        }) {
            request()
        }
    }
    func retry(_ id: String?) {
        var w = model.data
        for index in w.journal.indices
        where (id == nil || w.journal[index].id == id) && w.journal[index].status == .failed {
            w.journal[index].status = .queued
            w.journal[index].retryAfter = nil
            w.journal[index].error = nil
        }
        model.data = w
        request()
    }
    func request(refresh: Bool = false, full: Bool = false) {
        requested = true
        requestedRefresh = requestedRefresh || refresh
        fullRefresh = fullRefresh || full
        guard !active else { return }
        active = true
        Task {
            model.refreshing = true
            defer {
                active = false
                model.refreshing = false
                let pending = waiters
                waiters = []
                for waiter in pending { waiter.resume() }
            }
            while requested {
                requested = false
                let fetch = requestedRefresh
                let full = fullRefresh
                requestedRefresh = false
                fullRefresh = false
                if fetch { await reconcile(full: full) }
                await process()
            }
        }
    }
    func reconcile(full: Bool) async {
        nextPoll = Date().addingTimeInterval(60)
        let p = model.data.preferences
        if model.calendarReady {
            do {
                let calendar = try adapters.calendar(p.calendarProvider)
                if full || model.calendars.isEmpty {
                    let all = try await calendar.directory(grant: nil)
                    guard all.identity == p.calendarAccount else {
                        throw CueError("Calendar account changed. Reconnect.")
                    }
                    model.calendars = all.names
                    model.calendarSources = all.sources
                    model.existingCalendars = all.existing
                }
                if !p.calendar.isEmpty {
                    let page = try await calendar.changes(
                        p.calendar, workspace: model.data, selected: model.selected)
                    var w = model.data
                    let before = w
                    w.importCalendar(page)
                    if w.blocks != before.blocks || w.days != before.days { w.revision += 1 }
                    model.data = w
                }
                let days = [Day.monday(model.today), Day.monday(model.selected)]
                var intervals = [Busy]()
                let ranges = Set(days.map { Day.plus($0, -7) })
                let from = Day.date(ranges.min()!)
                let to = Day.date(Day.plus(ranges.max()!, 21))
                let spans =
                    to.timeIntervalSince(from) > 75 * 86400
                    ? ranges.sorted().map { (Day.date($0), Day.date(Day.plus($0, 21))) } : [(from, to)]
                for (start, end) in spans {
                    intervals += try await calendar.busy(p.calendars, from: start, to: end)
                }
                intervals.sort { $0.id < $1.id }
                if model.data.busy != intervals {
                    var updated = model.data
                    updated.busy = intervals
                    updated.revision += 1
                    model.data = updated
                }
                model.availability["calendar"] = nil
            } catch {
                model.availability["calendar"] = "Calendar · " + error.localizedDescription
                if (error as? APIError)?.status == 401 { model.accountsReady.remove(p.calendarProvider) }
                nextPoll = Date().addingTimeInterval(max(60, (error as? APIError)?.retryAfter ?? 0))
            }
        }
        if model.projectReady && (full || nextProject <= Date()) {
            nextProject = Date().addingTimeInterval(300)
            do {
                let project = try adapters.project(p.projectProvider)
                if full || model.projects.isEmpty { model.projects = try await project.projects() }
                if !p.project.isEmpty {
                    guard model.projects[p.project] != nil else {
                        throw CueError("The selected project is no longer accessible. Check the workspace.")
                    }
                    let data = try await project.snapshot(p.project, known: Array(model.data.issues.values))
                    model.teams = data.teams
                    model.owners = data.owners
                    var w = model.data
                    let before = w
                    w.importProject(data)
                    if w.issues != before.issues || w.days != before.days { w.revision += 1 }
                    if let name = model.projects[p.project] { w.preferences.projectName = name }
                    if data.teams.count == 1 {
                        w.preferences.team = data.teams.keys.first ?? ""
                    } else if data.teams[w.preferences.team] == nil {
                        w.preferences.team = ""
                    }
                    model.data = w
                }
                model.availability["project"] = nil
            } catch {
                model.availability["project"] = p.projectProvider.name + " · " + error.localizedDescription
                if (error as? APIError)?.status == 401 { model.accountsReady.remove(p.projectProvider) }
                nextProject = Date().addingTimeInterval(max(300, (error as? APIError)?.retryAfter ?? 0))
            }
        }
    }

    private func ready(_ item: WriteItem, _ w: Workspace) -> Bool {
        let batch = w.journal.filter { $0.batch == item.batch && $0.status != .verified && $0.id != item.id }
        if item.kind == .done && w.pendingPlans[item.batch] != nil { return batch.isEmpty }
        if item.kind == .issue {
            return !batch.contains { $0.kind == .milestone && $0.day?.date == item.issue?.milestoneDate }
        }
        if item.kind == .heading {
            return !batch.contains { $0.kind == .milestone && $0.day?.date == item.day?.date }
        }
        if item.kind == .relation {
            return !batch.contains {
                $0.kind == .issue && ($0.issue?.id == item.dependency || $0.issue?.id == item.issue?.id)
            }
        }
        return true
    }

    func process() async {
        let ids = model.unresolved.map(\.id)
        for id in ids {
            guard canWrite() else { return }
            guard let index = model.data.journal.firstIndex(where: { $0.id == id }) else { continue }
            var item = model.data.journal[index]
            let retry = item.status == .failed && (item.retryAfter ?? .distantFuture) <= Date()
            guard item.status == .queued || retry, model.accountsReady.contains(item.provider),
                ready(item, model.data)
            else { continue }
            let p = model.data.preferences
            if item.isCalendar {
                guard p.calendarProvider == item.provider,
                    p.calendar == item.destination && p.calendarAccount == item.account
                else { continue }
            } else if p.projectProvider != item.provider || p.project != item.destination
                || item.account != p.projectAccount
            {
                continue
            }
            if item.kind == .heading, let day = item.day?.date {
                // Only the returned milestone ID is new. Copying the entire
                // live row here would send changes the person never saw.
                item.day?.milestone.projectMilestoneID = model.data.days[day]?.milestone.projectMilestoneID
            }
            item.status = .sending
            item.error = nil
            item.attempts += 1
            item.retryAfter = nil
            model.data.journal[index] = item
            guard canWrite() else { return }
            do {
                if item.isCalendar {
                    let calendar = try adapters.calendar(item.provider)
                    if item.kind == .event, let b = item.block, let span = b.placement.interval,
                        model.data.blocks[b.id]?.placement != b.placement
                    {
                        let busy = try await calendar.busy(p.calendars, from: span.start, to: span.end)
                        guard busy.isEmpty else {
                            throw APIError(
                                status: 412, reason: "A meeting now occupies this hour. Choose a new time.")
                        }
                    }
                    let event = try await calendar.write(item)
                    var w = model.data
                    if let block = item.block { w.blocks[block.id] = event.block(previous: block) }
                    if let d = item.day?.date {
                        if let day = item.day {
                            w.days[d]?.milestone.title = day.milestone.title
                            w.days[d]?.milestone.integration = day.milestone.integration
                        }
                        w.days[d]?.milestone.calendarEventId = event.eventID
                        w.days[d]?.milestone.eventVersion = event.version
                    }
                    item.remoteID = event.eventID
                    item.remoteVersion = event.version
                    complete(item, &w)
                    model.data = w
                } else {
                    let result = try await adapters.project(item.provider).apply(item, workspace: model.data)
                    var w = model.data
                    item.remoteID = result.id
                    item.remoteVersion = result.version
                    item.remoteURL = result.url
                    if let day = item.day?.date {
                        if let proposed = item.day {
                            w.days[day]?.milestone.title = proposed.milestone.title
                            w.days[day]?.milestone.integration = proposed.milestone.integration
                        }
                        w.days[day]?.milestone.projectMilestoneID = item.remoteID
                        w.days[day]?.milestone.projectVersion = item.remoteVersion
                    }
                    if item.kind == .issue, let local = item.issue?.id {
                        guard var issue = result.issue else {
                            throw CueError("The project provider did not verify the saved task.")
                        }
                        if local != result.id,
                            w.issues[result.id]?.remoteID == result.id
                        {
                            w.issues[result.id] = nil
                        }
                        issue.id = local
                        if !item.provider.supportsOwners { issue.owner = item.issue?.owner ?? "" }
                        issue.detail = item.issue?.detail ?? ""
                        issue.blockedBy = item.issue?.blockedBy ?? []
                        issue.milestoneDate = issue.milestoneDate ?? item.issue?.milestoneDate
                        w.issues[local] = issue
                    }
                    complete(item, &w)
                    model.data = w
                }
            } catch {
                item.status = .failed
                item.error = error.localizedDescription
                if let api = error as? APIError, api.status == 412, let b = item.block, item.kind == .event {
                    item.status = .conflict
                    var external = model.data.blocks[b.id]
                    if let eventID = b.calendarEventId {
                        do {
                            if let entry = try await adapters.calendar(item.provider).record(
                                eventID, calendarID: item.destination),
                                !entry.deleted
                            {
                                external = entry.block(previous: external)
                            } else {
                                external = nil
                            }
                        } catch { item.status = .failed }
                    }
                    if item.status == .conflict {
                        model.data.conflicts[b.id] = Conflict(local: b, external: external)
                        model.data.blocks[b.id] = external
                    }
                } else if (error as? APIError)?.status == 412,
                    item.kind == .heading && item.day?.milestone.calendarEventId != nil
                        || item.kind == .milestone && item.day?.milestone.projectMilestoneID != nil
                        || item.kind == .issue && item.issue?.remoteID != nil
                {
                    item.status = .conflict
                    request(refresh: true, full: true)
                } else if (error as? APIError)?.temporary == true || error is URLError {
                    let backoff = min(
                        900.0, pow(2.0, Double(min(item.attempts, 9))) * 3 + Double.random(in: 0...2))
                    item.retryAfter = Date().addingTimeInterval(
                        max(backoff, (error as? APIError)?.retryAfter ?? 0))
                }
                if let i = model.data.journal.firstIndex(where: { $0.id == id }) { model.data.journal[i] = item }
            }
        }
    }
    private func complete(_ item: WriteItem, _ w: inout Workspace) {
        guard let index = w.journal.firstIndex(where: { $0.id == item.id }) else { return }
        w.journal[index] = item
        w.journal[index].status = .verified
        w.finishBatch(item.batch, at: model.nowSource())
        w.revision += 1
    }
}
