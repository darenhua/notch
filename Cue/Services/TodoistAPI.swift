import Foundation

/// Todoist supplies tasks and dates. Milestones, dependencies, reports and
/// completion of a Cue hour remain independent of Todoist task completion.
@MainActor final class TodoistAPI: ProjectAdapter {
    let provider = Integration.todoist
    private let client: RemoteClient
    init(_ client: RemoteClient) { self.client = client }
    private let base = URL(string: "https://api.todoist.com/api/v1/")!

    func identity(_ grant: Grant) async throws -> String {
        let user = try await client.request(provider, base.appendingPathComponent("user"), testing: grant)
        guard let id = user.text("id").nonempty ?? (user["id"] as? NSNumber)?.stringValue else {
            throw CueError("Couldn’t verify this Todoist account.")
        }
        return "todoist/" + id
    }
    private func list(_ resource: String, project: String? = nil) async throws -> [Object] {
        var query = ["limit": "100"]
        query["project_id"] = project
        var output = [Object]()
        var seen = Set<String>()
        while true {
            var parts = URLComponents(url: base.appendingPathComponent(resource), resolvingAgainstBaseURL: false)!
            parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
            guard let url = parts.url else { throw CueError("Invalid Todoist address.") }
            let page = try await client.request(provider, url)
            guard let rows = page["results"] as? [Object] else { throw CueError("Incomplete Todoist page.") }
            output += rows
            guard let cursor = page.text("next_cursor").nonempty else { return output }
            guard seen.insert(cursor).inserted else { throw CueError("Todoist returned a repeated page.") }
            query["cursor"] = cursor
        }
    }
    func projects() async throws -> [String: String] {
        var names = [String: String]()
        for row in try await list("projects") where !row.flag("is_deleted") && !row.flag("is_archived") {
            if let id = row.text("id").nonempty { names[id] = row.text("name").nonempty ?? id }
        }
        return names
    }
    private func issue(_ item: Object, project: String) throws -> Issue {
        guard item.text("project_id") == project, let id = item.text("id").nonempty,
            let title = item.text("content").nonempty, !item.flag("is_deleted")
        else {
            throw APIError(status: 412, reason: "This task moved or was deleted in Todoist.")
        }
        let done = item.flag("checked") || item.flag("is_completed") || !item.text("completed_at").isEmpty
        let day = String(item.object("due").text("date").prefix(10))
        return Issue(
            id: id, key: "T-" + String(id.suffix(5)), title: title, status: done ? "Completed" : "Open",
            closed: done, url: "https://app.todoist.com/app/task/" + Wire.segment(id),
            milestoneDate: Day.parse(day) == nil ? nil : day, remoteID: id,
            version: item.text("updated_at").nonempty, detail: item.text("description"))
    }
    private func read(_ id: String) async throws -> Object {
        let url = base.appendingPathComponent("tasks").appendingPathComponent(id)
        return try await client.request(provider, url)
    }
    func project(_ id: String) async throws -> ProjectData {
        var data = ProjectData()
        for row in try await list("tasks", project: id) where !row.flag("is_deleted") {
            data.issues.append(try issue(row, project: id))
        }
        return data
    }
    func snapshot(_ id: String, known: [Issue]) async throws -> ProjectData {
        var data = try await project(id)
        let active = Set(data.issues.map(\.id))
        // The list endpoint omits closed tasks. Check previously open tasks
        // missing from this page so a completed blocker can actually clear.
        for old in known {
            guard let remote = old.remoteID, !active.contains(remote) else { continue }
            if old.closed {
                var copy = old
                copy.id = remote
                data.issues.append(copy)
                continue
            }
            if old.status == "No longer in project" { continue }
            do {
                let row = try await read(remote)
                if row.text("project_id") == id && !row.flag("is_deleted") {
                    data.issues.append(try issue(row, project: id))
                }
            } catch let error as APIError where error.status == 404 { continue }
        }
        return data
    }

    func apply(_ op: WriteItem, workspace: Workspace) async throws -> ProjectReceipt {
        guard op.kind == .issue, let task = op.issue, let temporary = op.remoteID?.lowercased(),
            op.destination == workspace.preferences.project, op.account == workspace.preferences.projectAccount
        else {
            throw CueError("Choose a Todoist project before saving tasks.")
        }
        let uuid = op.id.lowercased()
        var args: Object = ["content": task.title, "description": task.detail]
        let creating = task.remoteID == nil
        var command: Object = ["uuid": uuid, "type": creating ? "item_add" : "item_update"]
        func matches(_ saved: Issue) -> Bool {
            saved.title.clean == task.title.clean && saved.detail.clean == task.detail.clean
                && (task.milestoneDate == nil || task.milestoneDate == saved.milestoneDate)
        }
        if let remote = task.remoteID {
            let source = try await read(remote)
            let existing = try issue(source, project: op.destination)
            if matches(existing) {
                return ProjectReceipt(id: remote, version: existing.version, issue: existing, url: existing.url)
            }
            guard let version = task.version, existing.version == version else {
                throw APIError(status: 412, reason: "The Todoist task changed. Review the latest version.")
            }
            args["id"] = remote
            if let day = task.milestoneDate, existing.milestoneDate != day {
                let due = source.object("due")
                guard !due.flag("is_recurring"), due.text("date").count <= 10, due.text("datetime").isEmpty else {
                    throw CueError("Change this timed or recurring due date in Todoist first.")
                }
                args["due"] = ["date": day]
            }
        } else {
            command["temp_id"] = temporary
            args["project_id"] = op.destination
            if let day = task.milestoneDate { args["due"] = ["date": day] }
        }
        command["args"] = args
        // The Sync API deduplicates by command UUID, including after a lost
        // response. Retain both identifiers for the entire journal operation.
        let body = try JSONSerialization.data(withJSONObject: [command])
        let response = try await client.request(
            provider, base.appendingPathComponent("sync"), method: "POST",
            form: ["commands": String(decoding: body, as: UTF8.self)])
        guard response.object("sync_status").text(uuid) == "ok",
            let id = task.remoteID ?? response.object("temp_id_mapping").text(temporary).nonempty
        else {
            throw CueError("Todoist couldn’t confirm this task. Check the project and retry this entry in Sync.")
        }
        let saved = try issue(try await read(id), project: op.destination)
        guard saved.remoteID == id, matches(saved) else {
            throw CueError("The saved Todoist task differs from the approved draft.")
        }
        return ProjectReceipt(id: id, version: saved.version, issue: saved, url: saved.url)
    }
}
