import AppKit
import SQLite3

/// One writer owns the workspace. A single SQLite row commits the accepted
/// draft, the remote journal and the verified projection together.
final class Storage {
    private var handle: OpaquePointer?
    private var lock: Int32 = -1
    let root: URL
    let editions: URL
    private let fm = FileManager.default
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    init(at path: URL? = nil) throws {
        root =
            try path
            ?? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Cue", isDirectory: true)
        editions = root.appendingPathComponent("Editions", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fm.createDirectory(
            at: editions, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        lock = Darwin.open(root.appendingPathComponent("workspace.lock").path, O_CREAT | O_RDWR, 0o600)
        guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            throw CueError("This workspace is already open in another copy of Cue.")
        }
        let file = root.appendingPathComponent("Cue.sqlite")
        guard
            sqlite3_open_v2(
                file.path, &handle, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil)
                == SQLITE_OK
        else {
            throw failure()
        }
        sqlite3_busy_timeout(handle, 1500)
        try execute("PRAGMA foreign_keys=ON; PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;")
        let version = try statement("PRAGMA user_version")
        defer { sqlite3_finalize(version) }
        guard sqlite3_step(version) == SQLITE_ROW, sqlite3_column_int(version, 0) <= 1 else {
            throw CueError("This database requires a newer version of Cue.")
        }
        if sqlite3_column_int(version, 0) == 0 {
            try execute(
                """
                BEGIN IMMEDIATE;
                CREATE TABLE IF NOT EXISTS workspace(id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL, body BLOB NOT NULL);
                PRAGMA user_version=1;
                COMMIT;
                """)
        }
        // Named projections let a local installation query its own schedule,
        // work graph and research without another service or a second writer.
        try execute(
            """
            CREATE VIEW IF NOT EXISTS cue_schedule AS
              SELECT e.key AS block_id, json_extract(e.value, '$.title') AS title,
                     json_extract(e.value, '$.placement') AS placement, e.value AS record
              FROM workspace w, json_each(CAST(w.body AS TEXT), '$.blocks') e;
            CREATE VIEW IF NOT EXISTS cue_milestones AS
              SELECT e.key AS date, json_extract(e.value, '$.milestone') AS milestone, e.value AS record
              FROM workspace w, json_each(CAST(w.body AS TEXT), '$.days') e;
            CREATE VIEW IF NOT EXISTS cue_issues AS
              SELECT e.key AS issue_id, json_extract(e.value, '$.title') AS title,
                     json_extract(e.value, '$.blockedBy') AS blockers, e.value AS record
              FROM workspace w, json_each(CAST(w.body AS TEXT), '$.issues') e;
            CREATE VIEW IF NOT EXISTS cue_research AS
              SELECT json_extract(e.value, '$.blockID') AS block_id, json_extract(e.value, '$.week') AS week,
                     json_extract(e.value, '$.version') AS version, json_extract(e.value, '$.report') AS report,
                     json_extract(e.value, '$.spec') AS spec
              FROM workspace w, json_each(CAST(w.body AS TEXT), '$.editions') e
              WHERE json_extract(e.value, '$.version') > 0;
            """)
    }
    deinit {
        if let handle { sqlite3_close_v2(handle) }
        if lock >= 0 {
            flock(lock, LOCK_UN)
            Darwin.close(lock)
        }
    }
    private func failure() -> CueError {
        CueError("Cue could not save its database. " + String(cString: sqlite3_errmsg(handle)))
    }
    private func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
    }
    private func statement(_ sql: String) throws -> OpaquePointer {
        var s: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &s, nil) == SQLITE_OK, let result = s else { throw failure() }
        return result
    }
    func save(_ w: Workspace) throws {
        let record = try JSON.encode(w)
        let stmt = try statement("INSERT OR REPLACE INTO workspace(id,revision,body) VALUES(1,?,?)")
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_bind_int64(stmt, 1, Int64(w.revision)) == SQLITE_OK else { throw failure() }
        let status = record.withUnsafeBytes {
            sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32($0.count), transient)
        }
        guard status == SQLITE_OK, sqlite3_step(stmt) == SQLITE_DONE else { throw failure() }
    }
    func load() throws -> Workspace {
        var w = Workspace()
        let s = try statement("SELECT body FROM workspace WHERE id=1")
        defer { sqlite3_finalize(s) }
        let result = sqlite3_step(s)
        if result == SQLITE_ROW, let bytes = sqlite3_column_blob(s, 0) {
            let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(s, 0)))
            w = try JSON.decode(Workspace.self, data)
            guard w.version == 1 else { throw CueError("Update Cue to read this workspace.") }
        } else if result != SQLITE_DONE {
            throw failure()
        }
        for i in w.journal.indices where w.journal[i].status == .sending {
            w.journal[i].status = .queued
        }
        // A rename may have succeeded just before a process exit. Rebuild
        // the index and missing Calendar completion from the immutable files.
        let indexed = Set(w.editions.map(\.id))
        for e in try readEditions() where !indexed.contains(e.id) {
            w.editions.append(e)
            if e.version > 0, let block = w.blocks[e.blockID], !block.isDone {
                try w.finish(block, at: e.completed)
            } else if e.version == 0, let date = Self.monday(e.week), w.weeks[date] == nil {
                w.weeks[date] = WeekInfo(direction: e.spec)
            }
        }
        for e in w.editions where e.version > 0 {
            if let destination = e.publication { w.queueReport(e, to: destination) }
            if let b = w.blocks[e.blockID], !b.isDone && b.type == .research { try w.finish(b, at: e.completed) }
        }
        return w
    }

    private struct Manifest: Codable {
        var blockID: String
        var week: String
        var title: String
        var completed: Date
        var parent: Int?
        var version: Int
        var sources: [String]
        var publication: ReportDestination?
    }
    private static func monday(_ week: String) -> String? {
        let p = week.components(separatedBy: "-W")
        guard p.count == 2, let year = Int(p[0]), let n = Int(p[1]), (1...53).contains(n),
            let d = Day.cal.date(from: DateComponents(weekday: 2, weekOfYear: n, yearForWeekOfYear: year)),
            Day.weekID(Day.key(d)) == week
        else { return nil }
        return Day.key(d)
    }
    private func readEditions() throws -> [Edition] {
        var list = [Edition]()
        for week in try fm.contentsOfDirectory(
            at: editions, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        {
            guard Self.monday(week.lastPathComponent) != nil else { continue }
            for dir in try fm.contentsOfDirectory(
                at: week, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            where dir.lastPathComponent.hasPrefix("v") {
                let manifest = dir.appendingPathComponent("manifest.json")
                guard fm.fileExists(atPath: manifest.path) else { continue }
                let m = try JSON.decode(Manifest.self, Data(contentsOf: manifest))
                guard m.week == week.lastPathComponent, String(format: "v%03d", m.version) == dir.lastPathComponent
                else { continue }
                func read(_ name: String) throws -> String {
                    try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
                }
                list.append(
                    try Edition(
                        week: m.week, blockID: m.blockID, title: m.title, completed: m.completed,
                        version: m.version, parent: m.parent,
                        sources: m.sources, input: read("input.md"), report: read("report.md"),
                        spec: read("spec.md"), publication: m.publication))
            }
        }
        return list.sorted { $0.id < $1.id }
    }
    func commit(_ e: Edition) throws {
        guard Self.monday(e.week) != nil else { throw CueError("Invalid week identifier.") }
        let previous = try readEditions().filter { $0.week == e.week }
        if let same = previous.first(where: { $0.blockID == e.blockID }) {
            guard
                same.version == e.version && same.report == e.report && same.spec == e.spec
                    && same.input == e.input
            else {
                throw CueError("This block already has an edition. Open it in History.")
            }
            return
        }
        let latest = previous.map(\.version).max()
        guard e.parent == latest, e.version == (latest ?? -1) + 1 else {
            throw CueError("A newer edition exists. Reopen Cue and review again.")
        }
        let folder = editions.appendingPathComponent(e.week, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try write(e, to: folder.appendingPathComponent(e.folder, isDirectory: true))
    }
    func write(_ e: Edition, to target: URL) throws {
        let temp = target.deletingLastPathComponent().appendingPathComponent(
            ".cue-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(
            at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { if fm.fileExists(atPath: temp.path) { try? fm.removeItem(at: temp) } }
        let manifest = Manifest(
            blockID: e.blockID, week: e.week, title: e.title, completed: e.completed, parent: e.parent,
            version: e.version, sources: e.sources, publication: e.publication)
        for (name, data) in [
            ("input.md", Data(e.input.utf8)), ("report.md", Data(e.report.utf8)), ("spec.md", Data(e.spec.utf8)),
            ("manifest.json", try JSON.encode(manifest)),
        ] {
            let url = temp.appendingPathComponent(name)
            try data.write(to: url, options: .withoutOverwriting)
            let f = try FileHandle(forWritingTo: url)
            try f.synchronize()
            try f.close()
        }
        try fm.moveItem(at: temp, to: target)
    }
    /// Move the entire closed database and evidence tree as a unit. Keep the
    /// advisory lock through the rename so a second process cannot race it.
    func archive() throws -> URL {
        try execute("PRAGMA wal_checkpoint(TRUNCATE)")
        let target = root.deletingLastPathComponent().appendingPathComponent(
            "Cue archive " + Day.key(Date()) + " " + UUID().uuidString.prefix(8))
        guard sqlite3_close(handle) == SQLITE_OK else { throw failure() }
        handle = nil
        do { try fm.moveItem(at: root, to: target) } catch {
            let file = root.appendingPathComponent("Cue.sqlite")
            if sqlite3_open_v2(file.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) != SQLITE_OK
            {
                throw CueError("Close and reopen Cue. The original workspace could not be archived.")
            }
            throw error
        }
        return target
    }
    @MainActor func export(_ e: Edition?, workspace: Workspace) throws {
        if let edition = e {
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.prompt = "Export here"
            if panel.runModal() == .OK, let folder = panel.url {
                try write(
                    edition,
                    to: folder.appendingPathComponent("Cue-\(edition.week)-\(edition.folder)", isDirectory: true))
            }
        } else {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Cue-\(Day.key(.now)).json"
            if panel.runModal() == .OK, let out = panel.url {
                try JSON.encode(workspace).write(to: out, options: .atomic)
            }
        }
    }
}
