#if DEBUG
    import Foundation

    extension Checks {
        static func providers() async throws {
            let day = Fixtures.friday
            let now = Day.at(day, 9)
            var w = Workspace()
            w.preferences.calendarAccount = "tester"
            w.preferences.calendar = "dedicated"
            w.preferences.calendars = []
            for (id, hour) in [("one", 11), ("two", 14), ("three", 16)] {
                w.drafts[id] = Block(
                    id: id, type: .execution, title: id, purpose: "Verify Friday",
                    placement: .timed(Day.at(day, hour)))
            }
            let review = w.forReview(.init(kind: .day, targetDate: day))
            try w.approve(review, at: now)
            let m = Planner(data: w, now: now)
            m.accountsReady.insert(.google)
            m.nowSource = { now }
            let client = RemoteClient()
            let engine = SyncEngine(m, client: client)
            var events = [String: Object]()
            var inserts = 0
            var updates = 0
            var gets = 0
            client.mock = { r in
                let id = r.url!.lastPathComponent
                if r.httpMethod == "GET" {
                    gets += 1
                    guard let event = events[id] else { throw APIError(status: 404, reason: "not found") }
                    return event
                }
                var body = try JSONSerialization.jsonObject(with: r.httpBody!) as! Object
                let entry = body.text("id")
                if r.httpMethod == "POST" {
                    inserts += 1
                    guard events[entry] == nil else { throw CueError("Attempted duplicate insert") }
                } else {
                    try require(
                        r.value(forHTTPHeaderField: "If-Match") == events[entry]?.text("etag"), "precondition")
                    updates += 1
                }
                body["etag"] = "version-\(inserts+updates)"
                events[entry] = body
                if inserts == 2 && updates == 0 { throw URLError(.networkConnectionLost) }
                return body
            }
            await engine.process()
            try require(
                m.unresolved.count == 1 && m.unresolved.first?.block?.id == "two"
                    && !m.data.morningDone.contains(day), "hold planning after two writes")
            let recovered = try JSON.decode(Workspace.self, JSON.encode(m.data))
            m.data = recovered
            m.data.journal[1].status = .queued
            let countBefore = gets
            await engine.process()
            try require(
                gets == countBefore + 1 && inserts == 3 && updates == 0 && m.unresolved.isEmpty
                    && m.data.morningDone.contains(day), "only uncertain item retried")
            try require(Moment.resolve(m.data, at: Day.at(day, 11)).block.id == "one", "verified first hour")
            var b = m.data.blocks["one"]!
            let eventID = b.calendarEventId!
            for placement in [Placement.anytime(day), Placement.timed(Day.at(day, 10))] {
                b.placement = placement
                m.data.drafts[b.id] = b
                let r = m.data.forReview(.init(kind: .day, targetDate: day))
                try m.data.approve(r, at: now)
                await engine.process()
                b = m.data.blocks[b.id]!
                try require(b.calendarEventId == eventID && m.unresolved.isEmpty, "conversion on same calendar ID")
                let event = events[eventID]!
                if placement.kind == .date {
                    try require(
                        event.text("transparency") == "transparent"
                            && event.object("end").text("date") == Day.plus(day, 1)
                            && event.object("start")["dateTime"] == nil, "all-day is free with exclusive end")
                } else {
                    try require(
                        event.text("transparency") == "opaque" && event.object("start")["date"] == nil,
                        "timed busy interval")
                }
            }
            var outside = events[eventID]!
            outside["etag"] = "external"
            outside["end"] = ["dateTime": Wire.stamp(Day.at(day, 11, 30))]
            m.data.importCalendar(
                CalendarPage(entries: [try CalendarEntry(outside)], cursor: "next", complete: false))
            try require(m.data.blocks["one"]?.minutes == 90, "preserve external duration")
            var edited = m.data.blocks["one"]!
            edited.placement = .timed(Day.at(day, 15))
            m.data.drafts["one"] = edited
            outside["start"] = ["dateTime": Wire.stamp(Day.at(day, 10, 30))]
            outside["etag"] = "racing"
            m.data.importCalendar(
                CalendarPage(entries: [try CalendarEntry(outside)], cursor: "next2", complete: false))
            try require(m.data.conflicts["one"] != nil, "competing edits")
            m.resolve(m.data.conflicts["one"]!, keepMine: false)
            let deleted = try CalendarEntry(["id": eventID, "status": "cancelled"])
            m.data.importCalendar(CalendarPage(entries: [deleted], cursor: "next3", complete: false))
            try require(
                m.data.blocks["one"] == nil && m.data.drafts["one"]?.placement == .suggested && m.review.count == 0
                    && events.count == 3, "external deletion")
            print("PASS lost response, readback, all-day conversion, external edits and deletion")
            try await project()
            try await researchPublication()
            try await taskOnlyProject()
        }

        static func taskOnlyProject() async throws {
            let client = RemoteClient(vault: TestCredentials())
            let day = Fixtures.friday
            var w = Workspace()
            w.preferences.projectAccount = "todoist/123"
            w.preferences.projectBackend = .todoist
            w.preferences.project = "work"
            w.issues["prior"] = Issue(id: "prior", title: "Existing blocker")
            w.draftIssues["task"] = Issue(
                id: "task", title: "Check + confirm", blockedBy: ["prior"], milestoneDate: day)
            var plan = DayPlan.empty(day)
            plan.milestone.title = "Local milestone"
            w.draftDays[day] = plan
            try w.approve(w.forReview(.init(kind: .week, targetDate: day)), at: Day.at(day, 9))
            try require(
                w.journal.count == 1 && w.journal.first?.provider == .todoist && w.journal.first?.kind == .issue,
                "only Todoist-supported writes")
            let model = Planner(data: w, now: Day.at(day, 9))
            model.accountsReady = [.todoist]
            let engine = SyncEngine(model, client: client)
            let token = try await client.authorize(.todoist, client: "", secret: "test-only")
            try client.install(token, provider: .todoist)
            var ids = Set<String>()
            var attempts = 0
            var saved = Object()
            client.transport = { req in
                try require(
                    req.url?.host == "api.todoist.com"
                        && req.value(forHTTPHeaderField: "Authorization") == "Bearer test-only",
                    "provider-bound request")
                if req.url?.lastPathComponent == "sync" {
                    let form = URLComponents(string: "?" + String(decoding: req.httpBody!, as: UTF8.self))!
                        .queryItems!
                    let command =
                        (try JSONSerialization.jsonObject(with: Data(form.first!.value!.utf8)) as! [Object])[0]
                    let args = command.object("args")
                    try require(
                        command.text("type") == "item_add" && args.text("content") == "Check + confirm"
                            && args.text("project_id") == "work" && args.object("due").text("date") == day,
                        "Todoist create contract")
                    let id = command.text("uuid")
                    ids.insert(id)
                    attempts += 1
                    saved = args
                    saved["id"] = "task-id"
                    saved["updated_at"] = "v1"
                    if attempts == 1 { throw URLError(.networkConnectionLost) }
                    return ["sync_status": [id: "ok"], "temp_id_mapping": [command.text("temp_id"): "task-id"]]
                }
                if req.url?.lastPathComponent == "tasks" { return ["results": []] }
                try require(req.url?.lastPathComponent == "task-id", "read back saved task")
                return saved
            }
            await engine.process()
            model.data = try JSON.decode(Workspace.self, JSON.encode(model.data))
            model.data.journal[0].status = .queued
            await engine.process()
            try require(
                attempts == 2 && ids.count == 1 && model.unresolved.isEmpty
                    && model.data.issues["task"]?.remoteID == "task-id", "deduplicated Todoist receipt")
            saved["checked"] = true
            let page = try await engine.adapters.project(.todoist).snapshot(
                "work", known: Array(model.data.issues.values))
            model.data.importProject(page)
            try require(
                model.data.issues["task"]?.closed == true && model.data.issues["task"]?.blockedBy == ["prior"]
                    && model.data.days[day]?.milestone.title == "Local milestone",
                "preserve local milestones and dependencies")
            print("PASS Todoist task-only sync, stable retry, completed task and local dependencies")
        }

        static func researchPublication() async throws {
            let (fixture, now) = Fixtures.example()
            let model = Planner(data: fixture, now: now)
            let client = RemoteClient()
            let engine = SyncEngine(model, client: client)
            model.accountsReady = [.linear]
            model.data.preferences.projectAccount = "linked-account"
            model.projects = ["demo": "Demo", "unrelated": "Another project"]
            engine.connections.selectProject("demo")
            model.go(.reflect)
            model.setNotes("Private input")
            model.reflect()
            let id = model.researchID!
            model.data.accounts[id]?.preview?.report = "Reviewed learning"
            model.data.accounts[id]?.preview?.spec = "Private spec"
            model.open(.complete(model.data.blocks[id]!))
            try require(
                model.unresolved.isEmpty && model.data.blocks[id]?.isDone == false && model.page == .reflect,
                "notch opens the reviewed report before sharing")
            let before = model.data
            model.previewOrCommit()
            try require(
                model.data.blocks[id]?.isDone == true && model.unresolved.count == 1
                    && model.unresolved.first?.kind == .document, "Done queues one report")
            let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: path) }
            let disk = try Storage(at: path)
            try disk.save(before)
            for edition in model.data.editions { try disk.commit(edition) }
            let recovered = try disk.load()
            try require(
                recovered.journal.first?.remoteID == model.unresolved.first?.remoteID
                    && recovered.journal.count == 1,
                "recover document from immutable edition")
            model.data = recovered
            var writes = 0
            var document = Object()
            client.mock = { request in
                let packet = try JSONSerialization.jsonObject(with: request.httpBody!) as! Object
                let vars = packet.object("variables")
                if packet.text("query").contains("documentCreate") {
                    let input = vars.object("input")
                    try require(
                        input.text("projectId") == "demo" && input.text("content") == "Reviewed learning"
                            && !String(decoding: request.httpBody!, as: UTF8.self).contains("Private"),
                        "share only reviewed report")
                    writes += 1
                    document = [
                        "id": input.text("id"), "title": input.text("title"), "project": ["id": "demo"],
                        "url": "https://linear.app/example/document/learning", "updatedAt": "v1",
                        "content": input.text("content"),
                    ]
                    throw URLError(.networkConnectionLost)
                }
                try require(vars.text("id") == document.text("id"), "read back stable document ID")
                return ["data": ["document": document]]
            }
            await engine.process()
            try require(
                model.unresolved.count == 1 && model.data.blocks[id]?.isDone == true,
                "document retry independent of completion")
            model.data.journal[0].status = .queued
            try disk.save(model.data)
            model.data = try disk.load()
            await engine.process()
            await engine.process()
            try require(
                model.unresolved.isEmpty && writes == 1 && model.data.journal[0].remoteURL == document.text("url"),
                "no duplicate document on a lost receipt")
            print("PASS project selection, reviewed report only, crash recovery and deduplicated Linear document")
        }

        static func project() async throws {
            let client = RemoteClient()
            let date = Fixtures.friday
            var w = Workspace()
            w.preferences.projectAccount = "tester"
            w.preferences.project = "project"
            w.preferences.team = "team"
            var d = DayPlan.empty(date)
            d.milestone.title = "Return to the invitation"
            w.draftDays[date] = d
            for id in ["Persist", "Render", "Integrate"] {
                w.draftIssues[id] = Issue(
                    id: id, title: id, blockedBy: id == "Integrate" ? ["Persist", "Render"] : [],
                    milestoneDate: date)
            }
            let r = w.forReview(.init(kind: .week, targetDate: date))
            try w.approve(r, at: Day.at(date, 9))
            let m = Planner(data: w, now: Day.at(date, 9))
            m.accountsReady = [.linear]
            let engine = SyncEngine(m, client: client)
            var objects = [String: Object]()
            var relations = [(String, String)]()
            client.mock = { request in
                let input = try JSONSerialization.jsonObject(with: request.httpBody!) as! Object
                let q = input.text("query")
                let vars = input.object("variables")
                if q.hasPrefix("mutation") {
                    let object = vars.object("input")
                    let id = object.text("id")
                    var row: Object = ["id": id, "project": ["id": "project"], "updatedAt": "v1"]
                    let resource: String
                    if q.contains("projectMilestoneCreate") {
                        resource = "projectMilestone"
                        row["name"] = object["name"]
                        row["targetDate"] = object["targetDate"]
                    } else if q.contains("issueRelationCreate") {
                        resource = "issueRelation"
                        row["type"] = "blocks"
                        row["issue"] = ["id": object.text("issueId")]
                        row["relatedIssue"] = ["id": object.text("relatedIssueId")]
                        relations.append((object.text("issueId"), object.text("relatedIssueId")))
                    } else {
                        resource = "issue"
                        row["title"] = object.text("title")
                        row["description"] = object["description"]
                        row["projectMilestone"] = ["id": object.text("projectMilestoneId"), "targetDate": date]
                        row["state"] = ["name": "Backlog"]
                    }
                    objects[id] = row
                    return ["data": [resource + "Create": ["success": true, resource: ["id": id]]]]
                }
                if q.contains("relations(") {
                    return [
                        "data": [
                            "issue": ["relations": ["nodes": [Object](), "pageInfo": ["hasNextPage": false]]]
                        ]
                    ]
                }
                let id = vars.text("id")
                let key =
                    q.contains("projectMilestone(id:")
                    ? "projectMilestone" : q.contains("issueRelation(id:") ? "issueRelation" : "issue"
                guard let row = objects[id] else { throw CueError("Missing readback") }
                return ["data": [key: row]]
            }
            await engine.process()
            try require(
                m.unresolved.isEmpty && m.data.blocks.isEmpty && objects.count == 6,
                "one milestone and five graph mutations")
            let required = Set(["Persist", "Render"].compactMap { m.data.issues[$0]?.remoteID })
            try require(
                relations.count == 2 && Set(relations.map { $0.0 }) == required
                    && relations.allSatisfy { $0.1 == m.data.issues["Integrate"]?.remoteID },
                "dependency direction")
            print("PASS Linear parallel issues and integration edges without calendar events")
        }
    }
#endif
