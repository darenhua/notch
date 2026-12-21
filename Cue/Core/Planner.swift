import PostHog
import SwiftUI

enum Page: String, CaseIterable {
    case projects = "Projects"
    case day = "Day"
    case week = "Week"
    case reflect = "Reflect"
    case history = "History"
    case sync = "Sync"
    case settings = "Settings"
    var icon: String {
        switch self {
        case .projects: "triangle"
        case .day: "rectangle.grid.1x2"
        case .week: "calendar"
        case .reflect: "sparkles"
        case .history: "clock.arrow.circlepath"
        case .sync: "arrow.triangle.2.circlepath"
        case .settings: "gearshape"
        }
    }
}
enum Sheet: Identifiable {
    case changed(WriteItem, WriteItem)
    case project(CueProject, ProjectPart?)
    case block(Block)
    case review(Review)
    case issue(Issue)
    case milestone(DayPlan)
    case overlap(Block, Block, Issue?)
    case welcome, help
    var id: String {
        switch self {
        case .changed(let item, _): "changed-" + item.id
        case .project(let p, let part): "project-" + p.id + (part?.id ?? "")
        case .block(let b): "block-" + b.id
        case .review(let r): r.id
        case .issue(let i): "issue-" + i.id
        case .milestone(let d): "milestone-" + d.date
        case .overlap(let b, _, _): "overlap-" + b.id
        case .welcome: "welcome"
        case .help: "help"
        }
    }
}

struct DraftSnapshot {
    var blocks: [String: Block]
    var days: [String: DayPlan]
    var issues: [String: Issue]
    var weeklyDays: Set<String>?
    var dailyIssues: Set<String>?
    init(_ w: Workspace) {
        blocks = w.drafts
        days = w.draftDays
        issues = w.draftIssues
        weeklyDays = w.weeklyDays
        dailyIssues = w.dailyIssues
    }
}

@MainActor final class Planner: ObservableObject {
    @Published var data: Workspace {
        didSet { onSave?(data) }
    }
    @Published var sampleProject = false
    @Published var page = Page.day
    var profile = WorkspaceProfile.main
    var profiles = [WorkspaceProfile.main]
    var onWorkspace: ((WorkspaceProfile) -> Void)?
    @Published var settingsTab = 0
    @Published var selected: String
    @Published var now: Date
    @Published var sheet: Sheet?
    @Published var message: String?
    @Published var error: String?
    @Published var researchID: String?
    @Published var editionID: String?
    @Published var instructions = ""
    @Published var reasoning = ""
    @Published var generating = false
    @Published var refreshing = false
    @Published var focusedID: String?
    @Published var undo: [DraftSnapshot] = []
    @Published var availability: [String: String] = [:]
    @Published var calendars: [String: String] = [:]
    @Published var projects: [String: String] = [:]
    @Published var teams: [String: String] = [:]
    @Published var owners: [String: String] = [:]
    var onReveal: (() -> Void)?
    var onPreview: (() -> Void)?
    @Published var previewing = false
    var onCredential: ((Integration, String) -> Void)?
    var onProject: ((String) -> Void)?
    var onCalendar: (() -> Void)?
    var onSystemDestination: ((String) -> Void)?
    @Published var calendarSources: [String: String] = [:]
    @Published var existingCalendars: [String: String] = [:]
    var onRetry: ((String?) -> Void)?
    var onFolder: (() -> Void)?
    @Published var hostStatus = [AssistantHost: CLIStatus]()
    @Published var checkingHosts = Set<AssistantHost>()
    @Published var signingInHost: AssistantHost?
    var onSave: ((Workspace) -> Void)?
    var onArchive: (() -> Void)?
    var onSync: (() -> Void)?
    var loadContext: (() async -> Void)?
    private var planRequest: PlanningTarget?
    var onConfirm: (() -> Void)?
    var onLogin: ((Bool) -> Void)?
    var onConnect: ((Integration) -> Void)?
    var onDisconnect: ((Integration) -> Void)?
    var onExport: ((Edition?) -> Void)?
    var onCommit: ((Edition) throws -> Void)?
    var prepare: ((String) -> Void)?
    var origin: Block?
    var session = UUID()
    var nowSource: () -> Date = { Date() }
    var window: (() -> Void)?
    var localDemo = false
    @Published var login = false
    @Published var savingProblem: String?
    @Published var loginNote = ""
    @Published var accountsReady: Set<Integration> = []
    @Published var connecting: Integration?
    @Published var waitingForBrowser = false
    var onReopenBrowser: (() -> Void)?
    var onRedirect: ((String) throws -> Void)?
    var registration = OAuthRegistration.configured()
    func clientID(_ provider: Integration) -> String {
        provider == .google
            ? data.preferences.googleClientID.nonempty ?? registration.googleID
            : data.preferences.linearClientID.nonempty ?? registration.linearID
    }
    var onCancelConnect: (() -> Void)?
    var calendarReady: Bool { accountsReady.contains(data.preferences.calendarProvider) }
    var projectReady: Bool { accountsReady.contains(data.preferences.projectProvider) }

    init(data: Workspace, now: Date) {
        self.data = data
        self.now = now
        selected = Day.key(now)
    }
    var today: String { Day.key(now) }
    var day: DayPlan { data.day(selected) }
    var week: String { Day.monday(selected) }
    var info: WeekInfo { data.weeks[week] ?? .init() }
    var work: [Block] { data.work(selected) }
    var unresolved: [WriteItem] { data.journal.filter { $0.status != .verified } }
    var target: PlanningTarget { .init(kind: page == .week ? .week : .day, targetDate: selected) }
    var review: Review {
        let automatic = data.blocks.values.first { b in
            !b.isDone && b.start <= now && b.day == today && b.planningTarget == target
        }
        return data.forReview(target, origin: origin ?? automatic)
    }
    var research: Block? { researchID.flatMap { data.blocks[$0] } }
    var researchChoices: [Block] {
        data.blocks.values.filter { $0.type == .research && !$0.isDone && $0.placement.kind != .suggested }
            .sorted { ($0.day, $0.start) > ($1.day, $1.start) }
    }
    func go(_ destination: Page, date: String? = nil) {
        if page != destination {
            PostHogSDK.shared.screen(destination.rawValue)
        }
        if page != destination || date != nil {
            session = UUID()
            generating = false
            reasoning = ""
            instructions = ""
            focusedID = nil
            origin = nil
            message = nil
        }
        page = destination
        if let date { selected = date }
        if page == .reflect && (research == nil || research?.isDone == true) {
            researchID = researchChoices.first?.id
        }
    }
    func open(_ action: NotchAction, from occurrence: Block? = nil) {
        if case .complete(let b) = action, b.type == .execution {
            finish(b)
            return
        }
        if case .issue(let issue) = action, let url = issue.url.webURL {
            NSWorkspace.shared.open(url)
            return
        }
        window?()
        switch action {
        case .plan(let t):
            if generating, planRequest == t, page == (t.kind == .week ? .week : .day), selected == t.targetDate {
                return
            }
            go(t.kind == .week ? .week : .day, date: t.targetDate)
            if let occurrence, occurrence.planningTarget == t, occurrence.start <= now && !occurrence.isDone {
                origin = occurrence
            }
            preparePlan(automatic: true)
        case .complete(let b), .reflect(let b):
            guard !b.isDone, data.blocks[b.id] != nil else {
                notify("Confirm this block before reflecting.")
                return
            }
            go(.reflect, date: b.day)
            researchID = b.id
            if case .complete = action {
                // A saved preview may have been prepared days ago. Keep the
                // destination visible before a report leaves the workspace.
                if willPublishReport && reflection.preview != nil {
                    notify("Review the report and its Linear project, then choose Done.")
                } else if reflection.text.nonempty != nil {
                    previewOrCommit()
                }
            }
        case .issue(let i):
            sheet = .issue(i)
        case .show(let b):
            if let t = b.planningTarget {
                open(.plan(t), from: b)
            } else {
                go(.day, date: b.day)
                sheet = .block(b)
            }
        case .capture:
            go(.day, date: today)
            add(.research)
        case .pin: break
        }
    }
    // Show cached content synchronously. Only propose new work after a
    // refresh, and never replace the user's unfinished choices on reopen.
    func preparePlan(automatic: Bool = false) {
        guard !generating else { return }
        let t = target
        planRequest = t
        let key = session
        func start() {
            if automatic {
                if t.kind == .week && (info.approved || review.count > 0) { return }
                if t.kind == .day && (dayAlreadyConfirmed || work.contains(where: { data.drafts[$0.id] != nil })) {
                    return
                }
            }
            if data.preferences.assistant {
                askAssistant(t.kind == .week ? "prepareWeek" : "prepareDay", refresh: false)
            } else if t.kind == .day {
                suggest(auto: automatic)
                if !day.picked.isEmpty && !dayAlreadyConfirmed
                    && work.contains(where: { $0.placement.kind != .timed && !$0.isDone })
                {
                    offerTimes(automatic: true)
                }
            } else if !automatic || !info.direction.isEmpty {
                proposeWeek()
            }
        }
        if let loadContext, !accountsReady.isEmpty {
            generating = true
            Task {
                await loadContext()
                guard key == session else { return }
                generating = false
                start()
            }
        } else {
            start()
        }
    }
    var localBlocks: [Block] {
        guard !data.preferences.calendar.isEmpty, accountsReady.contains(data.preferences.calendarProvider) else {
            return []
        }
        return data.work(selected, staged: false).filter { b in
            !b.isDone && b.calendarEventId == nil && data.drafts[b.id] == nil
                && !unresolved.contains(where: { $0.block?.id == b.id })
        }
    }
    func queueLocalDay() {
        let local = localBlocks
        guard !local.isEmpty else { return }
        markEdit()
        var w = data
        for b in local { w.drafts[b.id] = b }
        data = w
        sheet = .review(review)
    }
    var dayAlreadyConfirmed: Bool { data.days[selected]?.confirmed == true }
    func markEdit() {
        undo = Array((undo + [DraftSnapshot(data)]).suffix(25))
        data.revision += 1
        message = nil
    }
    func undoLast() {
        guard let before = undo.popLast() else { return }
        var w = data
        w.drafts = before.blocks
        w.draftDays = before.days
        w.draftIssues = before.issues
        w.weeklyDays = before.weeklyDays
        w.dailyIssues = before.dailyIssues
        w.revision += 1
        data = w
    }
    func discard() {
        let scope = Set(page == .week ? Day.week(selected) : [selected])
        markEdit()
        var w = data
        w.drafts = w.drafts.filter {
            !scope.contains($0.value.day) && !scope.contains(w.blocks[$0.key]?.day ?? $0.value.sourceDate ?? "")
        }
        for date in scope {
            if page == .day && w.weeklyDays?.contains(date) == true {
                w.draftDays[date]?.selected = w.days[date]?.selected
            } else {
                w.draftDays[date] = nil
                w.weeklyDays?.remove(date)
                if let original = w.movedHeadings?.removeValue(forKey: date), date != original {
                    w.headingConflicts[original] = date
                }
            }
        }
        w.draftIssues = w.draftIssues.filter { item in
            if page == .day && w.dailyIssues?.contains(item.key) != true { return true }
            return !scope.contains(item.value.milestoneDate ?? "")
        }
        w.dailyIssues?.formIntersection(w.draftIssues.keys)
        data = w
        focusedID = nil
    }
    func notify(_ text: String) {
        message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            if self?.message == text { self?.message = nil }
        }
    }
    func add(_ type: WorkType, placement: Placement? = nil) {
        let b = Block(
            type: type, title: "", purpose: "", placement: placement ?? .anytime(selected),
            planningTarget: type == .planning ? .init(kind: .day, targetDate: selected) : nil, sourceDate: selected
        )
        sheet = .block(b)
    }
    func edit(_ b: Block, issue: Issue? = nil) {
        guard !b.isDone else { return }
        markEdit()
        var w = data
        if let issue { w.stageIssue(issue, daily: page != .week) }
        var item = b
        if let old = w.blocks[b.id] { item.sourceDate = old.sourceDate }
        if item == w.blocks[b.id] { w.drafts.removeValue(forKey: b.id) } else { w.drafts[b.id] = item }
        data = w
        focusedID = b.id
    }
    func place(_ b: Block, _ placement: Placement, issue: Issue? = nil) {
        var moved = b
        if moved.placement == placement && data.blocks[b.id] == b { return }
        moved.sourceDate = b.sourceDate ?? b.day
        moved.placement = placement
        if let clash = data.staged.values.first(where: {
            $0.id != b.id && !$0.isDone && placement.overlaps($0.placement)
        }) {
            sheet = .overlap(moved, clash, issue)
            return
        }
        if data.busy.contains(where: { $0.placement.overlaps(placement) }) {
            error = "This time overlaps a meeting. Pick another hour."
            return
        }
        edit(moved, issue: issue)
        if b.day != moved.day { notify("Moved to \(Day.short(moved.day)) in your draft.") }
    }
    func displace(_ moved: Block, _ other: Block, issue: Issue?, to placement: Placement) {
        var previous = other
        previous.placement = placement
        markEdit()
        var w = data
        if let issue { w.stageIssue(issue, daily: page != .week) }
        w.drafts[other.id] = previous
        w.drafts[moved.id] = moved
        data = w
        sheet = nil
    }
    func drop(_ ids: [String], _ placement: Placement) -> Bool {
        guard let id = ids.first, let b = data.staged[id], !b.isDone else { return false }
        guard placement != b.placement else { return true }
        place(b, placement)
        return true
    }
    func suggest(auto: Bool = false) {
        if auto && work.filter({ $0.placement.kind == .timed }).count >= 3 { return }
        let suggestions = data.suggestions(selected)
        guard !suggestions.isEmpty else {
            if !auto {
                notify(
                    work.count >= 3
                        ? "Your plan already has three or more blocks."
                        : "Set a milestone, choose a ticket or add a block to get started.")
            }
            return
        }
        markEdit()
        for b in suggestions { data.drafts[b.id] = b }
        reasoning = "These are suggestions. Place only the ones you want to keep."
    }
    func offerTimes(automatic: Bool = false) {
        var remaining = work.filter { b in
            guard !b.isDone, b.placement.kind != .timed else { return false }
            if automatic {
                return b.placement.kind == .suggested && !b.issueIDs.isEmpty
                    && b.issueIDs.allSatisfy(day.picked.contains)
            }
            return true
        }
        if !data.preferences.calendars.isEmpty && !data.preferences.calendarAccount.isEmpty
            && (availability["calendar"] != nil || !accountsReady.contains(data.preferences.calendarProvider))
        {
            notify("Availability is offline. Place blocks manually or refresh Calendar before suggesting times.")
            return
        }
        if automatic && remaining.isEmpty { return }
        let preferred = day.picked
        remaining.sort { a, b in
            let pos1 =
                a.issueIDs.count == 1 ? preferred.firstIndex(of: a.issueIDs[0]) ?? Int.max : Int.max
            let pos2 =
                b.issueIDs.count == 1 ? preferred.firstIndex(of: b.issueIDs[0]) ?? Int.max : Int.max
            return pos1 == pos2 ? Workspace.byTime(a, b) : pos1 < pos2
        }
        var candidates = [Block]()
        var ready = Set(work.filter { $0.isDone }.flatMap(\.issueIDs))
        while let index = remaining.firstIndex(where: { candidate in
            let needs = candidate.issueIDs.flatMap { data.tickets[$0]?.blockedBy ?? [] }
            return needs.allSatisfy { dependency in
                data.tickets[dependency]?.closed == true || ready.contains(dependency)
                    || candidate.issueIDs.contains(dependency)
                    || work.contains { $0.placement.kind == .timed && $0.issueIDs.contains(dependency) }
            }
        }) {
            let next = remaining.remove(at: index)
            candidates.append(next)
            ready.formUnion(next.issueIDs)
        }
        if candidates.isEmpty && !remaining.isEmpty {
            notify("Resolve the open blockers or schedule their prerequisites first.")
            return
        }
        guard !candidates.isEmpty else {
            notify("Add work or prepare a day first.")
            return
        }
        var slots = data.slots(selected, now: now)
        guard !slots.isEmpty else {
            notify("No full hours are free. Keep these in Any time.")
            return
        }
        markEdit()
        var placed = 0
        var last: Date?
        let requested = min(candidates.count, slots.count)
        var placedIDs = Set(work.filter { $0.isDone }.flatMap(\.issueIDs))
        for var b in candidates {
            guard !slots.isEmpty else { break }
            let dependencies = Set(b.issueIDs.flatMap { data.tickets[$0]?.blockedBy ?? [] })
            if !dependencies.allSatisfy({ dep in
                data.tickets[dep]?.closed == true || placedIDs.contains(dep) || b.issueIDs.contains(dep)
                    || work.contains { $0.placement.kind == .timed && $0.issueIDs.contains(dep) }
            }) {
                continue
            }
            let after =
                work.filter {
                    !$0.isDone && $0.placement.kind == .timed && !dependencies.isDisjoint(with: $0.issueIDs)
                }.map(\.end).max() ?? .distantPast
            guard let earliest = slots.firstIndex(where: { $0 >= after }) else { continue }
            let withGap = slots.firstIndex(where: { t in
                t >= after && (last.map { t.timeIntervalSince($0) >= 7200 } ?? true)
            })
            let index = withGap.flatMap { slots.count - $0 >= requested - placed ? $0 : nil } ?? earliest
            let slot = slots[index]
            slots.removeFirst(index + 1)
            b.placement = .timed(slot)
            b.minutes = 60
            data.drafts[b.id] = b
            placedIDs.formUnion(b.issueIDs)
            placed += 1
            last = slot
        }
        let skipped = remaining.count + candidates.count - placed
        notify("Previewing \(placed) hour\(placed == 1 ? "" : "s"). \(skipped) left unplaced.")
    }
    func toggle(_ issue: Issue) {
        var d = day
        d.selected = d.picked.contains(issue.id) ? d.picked.filter { $0 != issue.id } : d.picked + [issue.id]
        markEdit()
        data.draftDays[selected] = d
    }
    func confirm(_ r: Review) {
        guard savingProblem == nil else {
            error = "Resolve the storage error before confirming."
            return
        }
        do {
            var changed = data
            try changed.approve(r, at: now)
            data = changed
            sheet = nil
            origin = nil
            undo = []
            PostHogSDK.shared.capture(
                "plan_confirmed",
                properties: [
                    "plan_kind": r.target.kind.rawValue, "block_count": r.blocks.count,
                    "issue_count": r.issues.count, "day_count": r.days.count,
                ])
            notify(
                unresolved.isEmpty ? "Plan saved on this Mac." : "Plan accepted. Check Sync for verified writes.")
            onConfirm?()
        } catch { self.error = error.localizedDescription }
    }
    func finish(_ b: Block) {
        do {
            try data.finish(b, at: now)
            PostHogSDK.shared.capture("block_completed", properties: ["block_type": b.type.rawValue])
            sheet = nil
            onConfirm?()
            notify("Block complete.")
        } catch { self.error = error.localizedDescription }
    }

    func resolve(_ conflict: Conflict, keepMine: Bool) {
        let id = conflict.id
        var w = data
        w.blocks[id] = conflict.external
        if keepMine {
            var b = conflict.local
            b.calendarEventId = conflict.external?.calendarEventId
            b.eventVersion = conflict.external?.eventVersion
            w.drafts[id] = b
        } else {
            w.drafts[id] = nil
        }
        let affected = Set(w.journal.filter { $0.block?.id == id && $0.status == .conflict }.map(\.batch))
        w.journal.removeAll { $0.block?.id == id && $0.status == .conflict }
        for key in affected {
            if let occurrence = w.pendingPlans.removeValue(forKey: key) {
                if !occurrence.isMorning {
                    w.journal.removeAll {
                        $0.batch == key && $0.kind == .done && $0.block?.id == occurrence.id
                            && $0.status == .queued
                    }
                }
                origin = occurrence
            }
        }
        w.conflicts[id] = nil
        w.revision += 1
        data = w
        undo = []
        notify(
            keepMine
                ? "Draft restored. Review and confirm the new placement."
                : "Calendar placement kept. Review the plan again.")
    }
    // The retry has to be approved against the new provider revision,
    // never silently upgrade a stale version on the user's behalf.
    func reapprove(_ item: WriteItem, current: WriteItem) {
        guard let index = data.journal.firstIndex(where: { $0.id == item.id }), data.journal[index] == item,
            current == latestVersion(of: item)
        else {
            error = "The provider changed. Refresh before reviewing again."
            return
        }
        var retry = item
        retry.issue?.version = current.issue?.version
        retry.day?.milestone.projectVersion = current.day?.milestone.projectVersion
        retry.day?.milestone.eventVersion = current.day?.milestone.eventVersion
        retry.status = .queued
        retry.error = nil
        retry.retryAfter = nil
        data.journal[index] = retry
        sheet = nil
        onConfirm?()
    }
    func latestVersion(of item: WriteItem) -> WriteItem? {
        guard item.status == .conflict else { return nil }
        var fresh = item
        switch item.kind {
        case .issue:
            guard let old = item.issue, let latest = data.issues[old.id], latest.remoteID == old.remoteID,
                latest.version != nil, latest.version != old.version
            else { return nil }
            fresh.issue = latest
        case .milestone:
            guard let id = item.day?.milestone.projectMilestoneID,
                let latest = data.days.values.first(where: { $0.milestone.projectMilestoneID == id }),
                latest.milestone.projectVersion != nil,
                latest.milestone.projectVersion != item.day?.milestone.projectVersion
            else { return nil }
            fresh.day = latest
        case .heading:
            guard let id = item.day?.milestone.calendarEventId,
                let latest = data.days.values.first(where: { $0.milestone.calendarEventId == id }),
                latest.milestone.eventVersion != nil,
                latest.milestone.eventVersion != item.day?.milestone.eventVersion
            else { return nil }
            fresh.day = latest
        default: return nil
        }
        return fresh
    }
    func resolveHeading(from local: String, to chosen: String) {
        guard let remote = data.headingConflicts[local] else { return }
        let previous = data.day(local)
        if chosen != local && data.day(chosen).milestone.title.nonempty != nil {
            error = "A different milestone already occupies that date. Resolve it in Linear first."
            return
        }
        var d = data.day(chosen)
        d.milestone = previous.milestone
        var moved = data.movedHeadings ?? [:]
        moved[chosen] = local
        data.movedHeadings = moved
        data.headingConflicts[local] = nil
        data.stageDay(d, weekly: true)
        data.revision += 1
        if ![local, remote].contains(selected) || Day.monday(chosen) != week { go(.week, date: chosen) }
        notify("Review the milestone date before saving to Calendar and Linear.")
    }
}
