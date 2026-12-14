import Foundation

/// The local store owns the plan and outbox even with an external destination.
/// Without a destination the store itself is the calendar and project database.
@MainActor protocol WorkspaceRepository: AnyObject {
    var root: URL { get }
    func load() throws -> Workspace
    func save(_ workspace: Workspace) throws
    func commit(_ edition: Edition) throws
    func archive() throws -> URL
    func export(_ edition: Edition?, workspace: Workspace) throws
}

extension Storage: WorkspaceRepository {}

enum CalendarAuthorization {
    case oauth
    case system(granted: Bool, request: @MainActor () async throws -> Void)
}

struct CalendarDirectory {
    var identity: String
    var names: [String: String]
    var managed: String?
    var initialBusyIDs: [String] = []
    var sources: [String: String] = [:]
    var existing: [String: String] = [:]
}

/// Return a complete page or an incremental page with its own cursor. Only a
/// complete page may tombstone missing events. Writes include verified IDs.
@MainActor protocol CalendarAdapter: AnyObject {
    var provider: Integration { get }
    var authorization: CalendarAuthorization { get }
    func directory(grant: Grant?) async throws -> CalendarDirectory
    func useCalendar(source: String?) async throws -> String
    func changes(_ id: String, workspace: Workspace, selected: String) async throws -> CalendarPage
    func busy(_ ids: [String], from: Date, to: Date) async throws -> [Busy]
    func record(_ eventID: String, calendarID: String) async throws -> CalendarEntry?
    func write(_ operation: WriteItem) async throws -> CalendarEntry
}

struct ProjectData {
    var milestones = [DayPlan]()
    var issues = [Issue]()
    var teams = [String: String]()
    var owners = [String: String]()
}
struct ProjectReceipt {
    let id: String
    var version: String?
    var issue: Issue?
    var url: String?
}

/// Project APIs translate their own wire formats here. An adapter can support
/// just tasks. Unsupported work stays in the repository and is never queued.
@MainActor protocol ProjectAdapter: AnyObject {
    var provider: Integration { get }
    func identity(_ grant: Grant) async throws -> String
    func projects() async throws -> [String: String]
    func project(_ id: String) async throws -> ProjectData
    func snapshot(_ id: String, known: [Issue]) async throws -> ProjectData
    func apply(_ operation: WriteItem, workspace: Workspace) async throws -> ProjectReceipt
}

extension ProjectAdapter {
    func snapshot(_ id: String, known: [Issue]) async throws -> ProjectData { try await project(id) }
}

/// Single composition point for production, self-hosted builds and test doubles.
@MainActor struct Adapters {
    let calendars: [Integration: any CalendarAdapter]
    let projects: [Integration: any ProjectAdapter]
    init(calendars: [any CalendarAdapter], projects: [any ProjectAdapter]) {
        self.calendars = Dictionary(uniqueKeysWithValues: calendars.map { ($0.provider, $0) })
        self.projects = Dictionary(uniqueKeysWithValues: projects.map { ($0.provider, $0) })
    }
    static func standard(_ client: RemoteClient, profile: WorkspaceProfile = .main) -> Adapters {
        Adapters(
            calendars: [CalendarAPI(client, profile: profile), SystemCalendar(profile: profile)],
            projects: [LinearAPI(client), TodoistAPI(client)])
    }
    func calendar(_ provider: Integration) throws -> any CalendarAdapter {
        guard let adapter = calendars[provider] else { throw CueError("This calendar provider is not installed.") }
        return adapter
    }
    func project(_ provider: Integration) throws -> any ProjectAdapter {
        guard let adapter = projects[provider] else { throw CueError("This project provider is not installed.") }
        return adapter
    }
}

extension CalendarAPI: CalendarAdapter {
    var provider: Integration { .google }
    var authorization: CalendarAuthorization { .oauth }
    func directory(grant: Grant?) async throws -> CalendarDirectory {
        let list = try await calendars(grant: grant)
        return CalendarDirectory(
            identity: list.identity, names: list.names, managed: list.managed, initialBusyIDs: [list.identity])
    }
    func useCalendar(source: String?) async throws -> String { try await ensureCalendar() }
    func changes(_ id: String, workspace: Workspace, selected: String) async throws -> CalendarPage {
        try await changes(calendar: id, token: workspace.syncToken)
    }
    func busy(_ ids: [String], from: Date, to: Date) async throws -> [Busy] {
        try await freeBusy(calendars: ids, from: from, to: to)
    }
    func record(_ eventID: String, calendarID: String) async throws -> CalendarEntry? {
        try await read(calendarID, eventID).map(CalendarEntry.init)
    }
}

extension SystemCalendar: CalendarAdapter {
    var provider: Integration { .apple }
    var authorization: CalendarAuthorization {
        .system(granted: authorized, request: { try await self.authorize() })
    }
    func directory(grant: Grant?) throws -> CalendarDirectory {
        let list = try options()
        return CalendarDirectory(
            identity: Self.account, names: list.names, sources: list.sources, existing: list.existing)
    }
    func useCalendar(source: String?) throws -> String {
        guard let source else { throw CueError("Choose a macOS calendar source.") }
        return try destination(source)
    }
}

extension LinearAPI: ProjectAdapter {
    var provider: Integration { .linear }
    func apply(_ operation: WriteItem, workspace: Workspace) async throws -> ProjectReceipt {
        let row = try await write(operation, workspace: workspace)
        guard let id = row.text("id").nonempty else { throw CueError("The project write has no ID.") }
        return ProjectReceipt(
            id: id, version: row.text("updatedAt").nonempty,
            issue: operation.kind == .issue ? Self.issue(row) : nil, url: row.text("url").nonempty)
    }
}

enum Wire {
    static func stamp(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }
    static func time(_ raw: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: raw) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: raw)
    }
    static func segment(_ value: String) -> String {
        value.addingPercentEncoding(
            withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))) ?? ""
    }
}
