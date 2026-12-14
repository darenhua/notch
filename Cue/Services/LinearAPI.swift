import Foundation

@MainActor final class LinearAPI {
    let client: RemoteClient
    init(_ client: RemoteClient) { self.client = client }

    private func graph(_ query: String, _ vars: Object = [:], grant: Grant? = nil) async throws -> Object {
        let result = try await client.request(
            .linear, URL(string: "https://api.linear.app/graphql")!, method: "POST",
            body: ["query": query, "variables": vars], testing: grant)
        if let err = result.objects("errors").first {
            let extensions = err.object("extensions")
            let code = extensions.text("code").lowercased()
            if code.contains("ratelimit") {
                throw APIError(status: 429, reason: "Linear’s rate limit was reached.", retryAfter: 90)
            }
            if code.contains("not_found") || err.text("message").lowercased().contains("entity not found") {
                throw APIError(status: 404, reason: "Linear record not found.")
            }
            if code.contains("unauthenticated") || code.contains("authentication") {
                throw APIError(status: 401, reason: "Reconnect Linear to continue syncing.")
            }
            if code.contains("forbidden") || code.contains("permission") {
                throw APIError(status: 403, reason: "Check Linear access to the selected project and team.")
            }
            // Provider errors may echo mutation arguments, including report content.
            throw CueError(
                "Linear could not apply this request. Check the selected project, team and permissions.")
        }
        guard let data = result["data"] as? Object else { throw CueError("Linear returned no data.") }
        return data
    }
    func identity(_ grant: Grant) async throws -> String {
        let v = try await graph("{viewer{id organization{id}}}", grant: grant).object("viewer")
        guard let id = v.text("id").nonempty, let org = v.object("organization").text("id").nonempty else {
            throw CueError("Linear could not verify this account.")
        }
        return org + "/" + id
    }
    private func pages(_ key: String, fields: String, parent: String? = nil, id: String? = nil) async throws
        -> [Object]
    {
        let connection = "\(key)(first:50,after:$cursor){nodes{\(fields)} pageInfo{hasNextPage endCursor}}"
        var query = "query($cursor:String){\(connection)}"
        var args = Object()
        if let parent, let id {
            query = "query($id:String!,$cursor:String){\(parent)(id:$id){\(connection)}}"
            args["id"] = id
        }
        var rows = [Object]()
        var cursors = Set<String>()
        while true {
            let r = try await graph(query, args)
            let data = parent.map { r.object($0) } ?? r
            guard let page = data[key] as? Object, let nodes = page["nodes"] as? [Object] else {
                throw CueError("Incomplete Linear page.")
            }
            rows += nodes
            let info = page.object("pageInfo")
            guard info.flag("hasNextPage") else { return rows }
            let cursor = info.text("endCursor")
            guard !cursor.isEmpty, cursors.insert(cursor).inserted else {
                throw CueError("Linear returned a repeated page.")
            }
            args["cursor"] = cursor
        }
    }
    private func names(_ rows: [Object]) -> [String: String] {
        var result = [String: String]()
        for row in rows { result[row.text("id")] = row.text("name") }
        return result
    }
    func projects() async throws -> [String: String] { try await names(pages("projects", fields: "id name")) }

    private static let issueFields =
        "id identifier title description url updatedAt state{name type} assignee{id} project{id} projectMilestone{id targetDate}"
    private static let milestoneFields = "id name targetDate description updatedAt project{id}"
    private static let relationFields = "id type issue{id identifier title url state{name type}} relatedIssue{id}"
    func project(_ id: String) async throws -> ProjectData {
        var data = ProjectData()
        data.teams = try await names(pages("teams", fields: "id name", parent: "project", id: id))
        data.owners = try await names(pages("members", fields: "id name", parent: "project", id: id))
        let milestones = try await pages(
            "projectMilestones", fields: Self.milestoneFields, parent: "project", id: id)
        for row in milestones {
            let d = row.text("targetDate")
            guard Day.parse(d) != nil else { continue }
            var day = DayPlan.empty(d)
            day.milestone = Milestone(
                title: row.text("name"), projectMilestoneID: row.text("id"),
                integration: row.text("description").nonempty, projectVersion: row.text("updatedAt"))
            data.milestones.append(day)
        }
        let keys =
            Self.issueFields + " inverseRelations(first:12){nodes{\(Self.relationFields)} pageInfo{hasNextPage}}"
        let rows = try await pages("issues", fields: keys, parent: "project", id: id)
        let primary = Set(rows.map { $0.text("id") })
        var foreign = [String: Issue]()
        for row in rows {
            var issue = Self.issue(row)
            var rels = row.rows("inverseRelations")
            if row.object("inverseRelations").object("pageInfo").flag("hasNextPage") {
                rels = try await pages(
                    "inverseRelations", fields: Self.relationFields, parent: "issue", id: issue.id)
            }
            for edge in rels where edge.text("type") == "blocks" {
                let prior = Self.issue(edge.object("issue"))
                guard !prior.id.isEmpty else { continue }
                issue.blockedBy.append(prior.id)
                if !primary.contains(prior.id) { foreign[prior.id] = prior }
            }
            data.issues.append(issue)
        }
        data.issues += foreign.values
        return data
    }
    static func issue(_ row: Object) -> Issue {
        let state = row.object("state")
        let id = row.text("id")
        return Issue(
            id: id, key: row.text("identifier"), title: row.text("title"), status: state.text("name"),
            closed: ["completed", "canceled"].contains(state.text("type")), url: row.text("url"),
            owner: row.object("assignee").text("id"),
            milestoneDate: row.object("projectMilestone").text("targetDate").nonempty,
            remoteID: id, version: row.text("updatedAt").nonempty, detail: row.text("description"))
    }

    private func read(_ resource: String, _ id: String, fields: String) async throws -> Object {
        try await graph("query($id:String!){\(resource)(id:$id){\(fields)}}", ["id": id]).object(resource)
    }
    func write(_ item: WriteItem, workspace w: Workspace) async throws -> Object {
        guard let id = item.remoteID else { throw CueError("Missing stable operation ID.") }
        let resource: String
        let fields: String
        let isUpdate: Bool
        var params = Object()
        switch item.kind {
        case .document:
            guard let edition = w.editions.first(where: { $0.id == item.editionID && $0.version > 0 }),
                let title = item.documentTitle?.nonempty, let report = edition.report.nonempty,
                item.account == w.preferences.projectAccount, item.destination == w.preferences.project
            else {
                throw CueError("Check the original report and its selected project before retrying.")
            }
            // Only the report shown in the review is sent. Never concatenate
            // the private input, sources or weekly spec into the document.
            resource = "document"
            fields = "id title project{id} updatedAt url content"
            isUpdate = false
            params["title"] = title
            params["projectId"] = item.destination
            params["content"] = report
        case .milestone:
            guard let d = item.day else { throw CueError("Missing milestone.") }
            resource = "projectMilestone"
            fields = Self.milestoneFields
            isUpdate = d.milestone.projectMilestoneID != nil
            params["name"] = d.milestone.title
            params["targetDate"] = d.date
            if let criteria = d.milestone.integration { params["description"] = criteria }
            if !isUpdate { params["projectId"] = item.destination }
        case .issue:
            guard let issue = item.issue else { throw CueError("Missing issue.") }
            resource = "issue"
            fields = Self.issueFields
            isUpdate = issue.remoteID != nil
            params["title"] = issue.title
            if let detail = issue.detail.nonempty { params["description"] = detail }
            if !isUpdate {
                guard let team = item.team?.nonempty else {
                    throw CueError("Choose a Linear team in Settings before creating issues.")
                }
                params["teamId"] = team
                params["projectId"] = item.destination
            }
            if let owner = issue.owner.nonempty {
                params["assigneeId"] = owner
            } else if isUpdate && item.removeOwner == true {
                params["assigneeId"] = NSNull()
            }
            if let date = issue.milestoneDate, let milestone = w.days[date]?.milestone.projectMilestoneID {
                params["projectMilestoneId"] = milestone
            }
        case .relation:
            guard let issue = item.issue, let prior = item.dependency,
                let source = w.issues[prior]?.remoteID, let target = w.issues[issue.id]?.remoteID
            else {
                throw CueError("The two issues must exist in Linear before connecting them.")
            }
            resource = "issueRelation"
            fields = Self.relationFields
            isUpdate = false
            let existing = try await pages("relations", fields: fields, parent: "issue", id: source)
            if let edge = existing.first(where: {
                $0.text("type") == "blocks" && $0.object("relatedIssue").text("id") == target
            }) {
                return edge
            }
            params["type"] = "blocks"
            params["issueId"] = source
            params["relatedIssueId"] = target
        default: throw CueError("Invalid Linear write.")
        }
        func matches(_ result: Object) -> Bool {
            guard result.text("id").lowercased() == id.lowercased() else { return false }
            switch item.kind {
            case .document:
                // Linear normalizes Markdown on write. Verify the UUID, parent,
                // title and nonempty body without overwriting edits on retry.
                return result.object("project").text("id") == item.destination
                    && result.text("title") == params.text("title") && result.text("content").nonempty != nil
                    && result.text("url").webURL != nil
            case .issue:
                if result.object("project").text("id") != item.destination
                    || result.text("title") != params.text("title")
                {
                    return false
                }
                if let description = params["description"] as? String,
                    result.text("description").clean != description.clean
                {
                    return false
                }
                if let milestone = params["projectMilestoneId"] as? String,
                    result.object("projectMilestone").text("id") != milestone
                {
                    return false
                }
                if params["assigneeId"] != nil, result.object("assignee").text("id") != params.text("assigneeId") {
                    return false
                }
                return true
            case .milestone:
                return result.object("project").text("id") == item.destination
                    && result.text("name") == params.text("name")
                    && result.text("targetDate") == params.text("targetDate")
                    && (params["description"] == nil || result.text("description") == params.text("description"))
            case .relation:
                return result.text("type") == "blocks"
                    && result.object("issue").text("id") == params.text("issueId")
                    && result.object("relatedIssue").text("id") == params.text("relatedIssueId")
            default: return false
            }
        }
        if isUpdate || item.attempts > 1 {
            do {
                let old = try await read(resource, id, fields: fields)
                if matches(old) { return old }
                let expected = item.issue?.version ?? item.day?.milestone.projectVersion
                guard isUpdate, old.object("project").text("id") == item.destination,
                    expected == old.text("updatedAt")
                else {
                    throw APIError(
                        status: 412, reason: "Linear changed. Refresh the project and review this item.")
                }
            } catch let e as APIError where !isUpdate && e.status == 404 {
                // The previous insert did not reach Linear. Reuse its ID.
            }
        }
        let stem = resource.prefix(1).uppercased() + resource.dropFirst()
        let verb = isUpdate ? "Update" : "Create"
        let method = resource + verb
        var vars = Object()
        if isUpdate { vars["id"] = id } else { params["id"] = id }
        vars["input"] = params
        let query =
            "mutation(\(isUpdate ? "$id:String!,":"")$input:\(stem)\(verb)Input!){\(method)(\(isUpdate ? "id:$id,":"")input:$input){success \(resource){id}}}"
        let payload = try await graph(query, vars).object(method)
        guard payload.flag("success"), payload.object(resource).text("id").lowercased() == id.lowercased() else {
            throw CueError("Linear did not confirm the write.")
        }
        let result = try await read(resource, id, fields: fields)
        guard matches(result) else {
            throw CueError("The saved Linear record differs from the proposal. Refresh and check.")
        }
        return result
    }
}
