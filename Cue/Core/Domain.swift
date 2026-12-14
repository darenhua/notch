import Foundation

struct CueError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nonempty: String? { clean.isEmpty ? nil : clean }
    var webURL: URL? {
        guard let url = URL(string: clean), ["https", "http"].contains(url.scheme?.lowercased()),
            url.host != nil, url.user == nil, url.password == nil
        else { return nil }
        return url
    }
}

enum Day {
    static var cal: Calendar {
        var value = Calendar(identifier: .iso8601)
        value.timeZone = TimeZone.autoupdatingCurrent
        return value
    }
    static func key(_ date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func parse(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...9999).contains(p[0]), (1...12).contains(p[1]), (1...31).contains(p[2]),
            let d = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])),
            self.key(d) == key
        else { return nil }
        return d
    }
    static func date(_ key: String) -> Date { parse(key) ?? cal.startOfDay(for: .now) }
    static func plus(_ key: String, _ days: Int) -> String {
        self.key(cal.date(byAdding: .day, value: days, to: date(key))!)
    }
    static func at(_ day: String, _ hour: Int, _ minute: Int = 0) -> Date {
        if hour == 24 { return date(plus(day, 1)) }
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: date(day)) ?? date(day)
    }
    static func index(_ day: String) -> Int { (cal.component(.weekday, from: date(day)) + 5) % 7 }
    static func monday(_ day: String) -> String { plus(day, -index(day)) }
    static func week(_ day: String) -> [String] {
        let m = monday(day)
        return (0..<7).map { plus(m, $0) }
    }
    static func weekID(_ day: String) -> String {
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date(day))
        return String(format: "%04d-W%02d", c.yearForWeekOfYear!, c.weekOfYear!)
    }
    static func weekday(_ day: String) -> String { date(day).formatted(.dateTime.weekday(.wide)) }
    static func short(_ day: String) -> String {
        date(day).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
    static func description(_ date: Date, relativeTo today: String) -> String {
        let d = key(date)
        if d == today { return "Today" }
        if d == plus(today, 1) { return "Tomorrow" }
        return short(d)
    }
}

enum WorkType: String, CaseIterable, Codable, Identifiable {
    case research, planning, execution
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .research: "scope"
        case .planning: "calendar"
        case .execution: "bolt.fill"
        }
    }
    static func defaults(_ day: String) -> [WorkType] {
        switch Day.index(day) {
        case 0: [.research]
        case 1: [.research, .planning]
        default: [.execution]
        }
    }
}

enum TargetKind: String, Codable, CaseIterable { case day, week }
struct PlanningTarget: Codable, Equatable {
    var kind: TargetKind
    var targetDate: String
}
enum PlacementKind: String, Codable { case suggested, date, timed }

struct Placement: Codable, Equatable {
    var kind: PlacementKind
    var date: String?
    var start: Date?
    var end: Date?

    static let suggested = Placement(kind: .suggested)
    static func anytime(_ date: String) -> Placement { Placement(kind: .date, date: date) }
    static func timed(_ start: Date, minutes: Int = 60) -> Placement {
        Placement(kind: .timed, start: start, end: start.addingTimeInterval(Double(minutes) * 60))
    }
    var day: String? { start.map(Day.key) ?? date }
    var interval: DateInterval? {
        guard kind == .timed, let start, let end, end > start else { return nil }
        return DateInterval(start: start, end: end)
    }
    var label: String {
        if let i = interval { return "\(Day.time(i.start)) – \(Day.time(i.end))" }
        return kind == .date ? "Any time" : "Suggested"
    }
    var description: String { day.map { Day.short($0) + " · " + label } ?? label }
    func overlaps(_ other: Placement) -> Bool {
        guard let a = interval, let b = other.interval else { return false }
        return a.start < b.end && b.start < a.end
    }
    func validate() throws {
        switch kind {
        case .suggested: if start == nil && end == nil && date == nil { return }
        case .date: if start == nil && end == nil && date.flatMap(Day.parse) != nil { return }
        case .timed: if interval != nil && date == nil { return }
        }
        throw CueError("That placement has an invalid date or time.")
    }
}

struct Block: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var type: WorkType
    var title: String
    var purpose: String
    var minutes = 60
    var issueIDs: [String] = []
    var placement = Placement.suggested
    var planningTarget: PlanningTarget?
    var calendarEventId: String?
    var eventVersion: String?
    var completedAt: Date?
    var links: [String]?
    var notes: String?
    var question: String?
    var milestone: String?
    var sourceDate: String?
    var rank: Int?

    // Retain the v1 SQLite and assistant wire contracts at the encoding boundary.
    enum CodingKeys: String, CodingKey {
        case id, type, title, purpose, minutes, placement, planningTarget, calendarEventId, eventVersion
        case completedAt, links, notes, question, milestone, sourceDate, rank
        case issueIDs = "linearIssueIds"
    }

    var day: String { placement.day ?? sourceDate ?? "" }
    var isMorning: Bool { id == "morning-" + day && type == .planning && calendarEventId == nil }
    var isDone: Bool { completedAt != nil }
    var start: Date { placement.start ?? .distantFuture }
    var end: Date { placement.end ?? .distantFuture }
    static func morning(_ day: String) -> Block {
        Block(
            id: "morning-" + day, type: .planning, title: "Plan my day",
            purpose: "Choose the work that matters today.", placement: .timed(Day.at(day, 9)),
            planningTarget: .init(kind: .day, targetDate: day))
    }
    func validate() throws {
        guard id.nonempty != nil, id.utf8.count < 256, title.nonempty != nil, minutes > 0,
            Day.parse(day) != nil
        else { throw CueError("Give this block a title, date and valid duration.") }
        if type == .planning {
            guard let target = planningTarget, Day.parse(target.targetDate) != nil else {
                throw CueError("Choose what this planning block should open.")
            }
        } else if planningTarget != nil {
            throw CueError("Only planning blocks have a planning target.")
        }
        try placement.validate()
    }
}

struct Milestone: Codable, Equatable {
    var title = ""
    var calendarEventId: String?
    var projectMilestoneID: String?
    var eventVersion: String?
    var integration: String?
    var projectVersion: String?
    enum CodingKeys: String, CodingKey {
        case title, calendarEventId, eventVersion, integration
        case projectMilestoneID = "linearMilestoneId"
        case projectVersion = "linearVersion"
    }
}
struct DayPlan: Codable, Equatable, Identifiable {
    var id: String { date }
    var date: String
    var types: [WorkType]
    var milestone: Milestone
    var selected: [String]?
    var confirmed: Bool?
    var picked: [String] { selected ?? [] }
    static func empty(_ day: String) -> DayPlan {
        DayPlan(date: day, types: WorkType.defaults(day), milestone: .init())
    }
}
struct Issue: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var key = ""
    var title: String
    var status = "Backlog"
    var closed = false
    var url = ""
    var blockedBy: [String] = []
    var owner = ""
    var milestoneDate: String?
    var remoteID: String?
    var version: String?
    var detail = ""
    var label: String { key.nonempty ?? String(id.prefix(6)).uppercased() }
}
extension Issue {
    enum CodingKeys: String, CodingKey {
        case id, key, title, status, closed, url, blockedBy, owner, milestoneDate, version, detail
        case remoteID = "linearID"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        key = try c.decodeIfPresent(String.self, forKey: .key) ?? ""
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "Backlog"
        closed = try c.decodeIfPresent(Bool.self, forKey: .closed) ?? false
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        blockedBy = try c.decodeIfPresent([String].self, forKey: .blockedBy) ?? []
        owner = try c.decodeIfPresent(String.self, forKey: .owner) ?? ""
        milestoneDate = try c.decodeIfPresent(String.self, forKey: .milestoneDate)
        remoteID = try c.decodeIfPresent(String.self, forKey: .remoteID)
        version = try c.decodeIfPresent(String.self, forKey: .version)
        detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
    }
}

struct Busy: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var title = "Busy"
    var placement: Placement
}
struct WeekInfo: Codable, Equatable {
    var direction = ""
    var sources = ""
    var approved = false
}
struct DayDraft: Codable, Equatable {
    var operation: String
    var planRevision: Int
    var targetDate: String
    var timeZone: String
    var days: [DayPlan]
    var blocks: [Block]
    var issues: [Issue]?
    var explanation: String?
    var removeSuggestionIDs: [String]?
}
struct CalendarChange: Codable, Equatable {
    var blockId: String
    var calendarEventId: String?
    var expectedVersion: String?
    var placement: Placement
}
struct Confirmation: Codable, Equatable {
    var operation = "confirm"
    var requestId = UUID().uuidString
    var baseRevision: Int
    var timeZone: String
    var calendarChanges: [CalendarChange]
    var projectChanges: [Issue]
    enum CodingKeys: String, CodingKey {
        case operation, requestId, baseRevision, timeZone, calendarChanges
        case projectChanges = "linearChanges"
    }
}

struct Reflection: Codable, Equatable {
    var text = ""
    var revision = 0
    var preview: Pair?
    var publishReport: Bool?
}
struct Pair: Codable, Equatable {
    var report: String
    var spec: String
    var parent: Int
    var revision: Int
}
struct Edition: Codable, Equatable, Identifiable {
    var id: String { week + "/" + folder }
    var week: String
    var blockID: String
    var title: String
    var completed: Date
    var version: Int
    var parent: Int?
    var sources: [String]
    var input: String
    var report: String
    var spec: String
    var publication: ReportDestination?
    var folder: String { String(format: "v%03d", version) }
}

struct ReportDestination: Codable, Equatable {
    var provider: Integration = .linear
    var documentID = UUID().uuidString.lowercased()
    let account: String
    let project: String
}

enum Integration: String, Codable, CaseIterable {
    case google, apple, linear, todoist
    var calendar: Bool { self == .google || self == .apple }
    var name: String {
        switch self {
        case .google: "Google Calendar"
        case .apple: "Apple Calendar"
        case .linear: "Linear"
        case .todoist: "Todoist"
        }
    }
    var slot: String { calendar ? "calendar" : "project" }
    var supportsDocuments: Bool { self == .linear }
    var supportsMilestones: Bool { self == .linear }
    var supportsOwners: Bool { self == .linear }
    var supportsDependencies: Bool { self == .linear }
    var requiresTeam: Bool { self == .linear }
}

struct Preferences: Codable, Equatable {
    var paused = false
    var notifications = false
    var planningDays = [0, 1, 2, 3, 4, 5]
    var startHour = 10
    var endHour = 18
    var screenID: String?
    var inset = false
    var reduceMotion = false
    var strength = 1.0
    var assistant = false
    var assistantHost: AssistantHost?
    var codexExecutable: String?
    var executable = ""
    var googleClientID = ""
    var calendar = ""
    var calendarName = ""
    var calendars = ["primary"]
    var linearClientID = ""
    var project = ""
    var projectName = ""
    var team = ""
    var calendarAccount = ""
    var systemLinked: Bool?
    var projectAccount = ""
    var projectBackend: Integration?
    var calendarBackend: Integration?
    var publishReports: Bool?
    enum CodingKeys: String, CodingKey {
        case paused, notifications, planningDays, startHour, endHour, screenID, inset, reduceMotion, strength
        case assistant, assistantHost, codexExecutable, executable, googleClientID, calendar, calendarName,
            calendars
        case linearClientID, project, projectName, team, systemLinked, projectBackend, calendarBackend,
            publishReports
        case calendarAccount = "googleAccount"
        case projectAccount = "linearAccount"
    }

    // Older workspaces identify the EventKit route by its account sentinel.
    var calendarProvider: Integration {
        calendarBackend ?? (calendarAccount == "macOS Calendar" ? .apple : .google)
    }
    var projectProvider: Integration { projectBackend ?? .linear }
    var calendarBound: Bool { !calendar.isEmpty && !calendarAccount.isEmpty }
    var projectBound: Bool { !project.isEmpty && !projectAccount.isEmpty }
    var projectLabel: String { projectName.nonempty ?? projectProvider.name }

}

struct Conflict: Codable, Equatable, Identifiable {
    var id: String { local.id }
    var local: Block
    var external: Block?
}

struct Workspace: Codable, Equatable {
    var version = 1
    var portfolio: Portfolio?
    var revision = 0
    var days: [String: DayPlan] = [:]
    var weeks: [String: WeekInfo] = [:]
    var blocks: [String: Block] = [:]
    var issues: [String: Issue] = [:]
    var busy: [Busy] = []
    var drafts: [String: Block] = [:]
    var draftDays: [String: DayPlan] = [:]
    var draftIssues: [String: Issue] = [:]
    // An unfinished weekly graph must never be submitted by a personal move.
    var weeklyDays: Set<String>?
    var dailyIssues: Set<String>?
    var morningDone: Set<String> = []
    var accounts: [String: Reflection] = [:]
    var editions: [Edition] = []
    var conflicts: [String: Conflict] = [:]
    var headingConflicts: [String: String] = [:]
    var movedHeadings: [String: String]?
    var preferences = Preferences()
    var journal: [WriteItem] = []
    var pendingPlans: [String: Block] = [:]
    var syncToken: String?
    var calendarSync: Date?
    var projectSync: Date?
    var acknowledged = false
    enum CodingKeys: String, CodingKey {
        case version, portfolio, revision, days, weeks, blocks, issues, busy, drafts, draftDays, draftIssues
        case weeklyDays, dailyIssues, morningDone, accounts, editions, conflicts, headingConflicts
        case movedHeadings, preferences, journal, pendingPlans, syncToken, calendarSync, acknowledged
        case projectSync = "linearSync"
    }

    mutating func stageDay(_ day: DayPlan, weekly: Bool) {
        if weekly {
            if weeklyDays == nil { weeklyDays = [] }
            weeklyDays?.insert(day.date)
        } else {
            weeklyDays?.remove(day.date)
        }
        draftDays[day.date] = day
    }
    mutating func stageIssue(_ issue: Issue, daily: Bool) {
        if daily {
            if dailyIssues == nil { dailyIssues = [] }
            dailyIssues?.insert(issue.id)
        } else {
            dailyIssues?.remove(issue.id)
        }
        draftIssues[issue.id] = issue
    }
    func day(_ date: String) -> DayPlan { draftDays[date] ?? days[date] ?? .empty(date) }
    var staged: [String: Block] { blocks.merging(drafts) { _, new in new } }
    var tickets: [String: Issue] { issues.merging(draftIssues) { _, new in new } }
    func work(_ day: String, staged useDrafts: Bool = true) -> [Block] {
        (useDrafts ? staged : blocks).values.filter { $0.day == day }.sorted(by: Self.byTime)
    }
    static func byTime(_ lhs: Block, _ rhs: Block) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.placement.kind != rhs.placement.kind {
            return lhs.placement.kind.rawValue < rhs.placement.kind.rawValue
        }
        if lhs.rank != rhs.rank { return (lhs.rank ?? Int.max) < (rhs.rank ?? Int.max) }
        if lhs.title != rhs.title { return lhs.title < rhs.title }
        return lhs.id < rhs.id
    }
    func blockers(_ issue: Issue) -> [String] {
        issue.blockedBy.compactMap { id in
            guard let b = tickets[id] else { return id }
            return b.closed ? nil : (b.key.nonempty ?? b.title)
        }
    }
    func morning(_ day: String) -> Block? {
        guard preferences.planningDays.contains(Day.index(day)), !morningDone.contains(day) else { return nil }
        return .morning(day)
    }
    func slots(_ day: String, now: Date, excluding: String? = nil, draft: Bool = true) -> [Date] {
        let p = preferences
        var intervals =
            busy.map(\.placement) + (draft ? staged : blocks).values.filter { $0.id != excluding }.map(\.placement)
        intervals += journal.filter { $0.status != .verified && $0.kind == .event && $0.block?.id != excluding }
            .compactMap { $0.block?.placement }
        if let plan = morning(day) { intervals.append(plan.placement) }
        guard p.startHour < p.endHour else { return [] }
        return (p.startHour..<p.endHour).map { Day.at(day, $0) }.filter { start in
            start >= now && !intervals.contains { $0.overlaps(.timed(start)) }
        }
    }
    func latest(_ date: String) -> Edition? {
        let key = Day.weekID(date)
        return editions.filter { $0.week == key }.max { $0.version < $1.version }
    }
}

enum WriteKind: String, Codable { case event, done, heading, milestone, issue, relation, document }
enum WriteState: String, Codable { case queued, sending, verified, failed, conflict }
struct WriteItem: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var batch: String
    var kind: WriteKind
    var account: String
    var destination: String
    var block: Block?
    var day: DayPlan?
    var issue: Issue?
    var dependency: String?
    var status = WriteState.queued
    var error: String?
    var remoteID: String?
    var remoteVersion: String?
    var attempts = 0
    var team: String?
    var removeOwner: Bool?
    var retryAfter: Date?
    var adapter: Integration?
    var editionID: String?
    var documentTitle: String?
    var remoteURL: String?
    var isCalendar: Bool { kind == .event || kind == .done || kind == .heading }
    var provider: Integration {
        adapter ?? (isCalendar ? (account == "macOS Calendar" ? .apple : .google) : .linear)
    }
    var title: String { documentTitle ?? block?.title ?? day?.milestone.title ?? issue?.title ?? "Update" }
}
enum JSON {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(value)
    }
    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(type, from: data)
    }
}
