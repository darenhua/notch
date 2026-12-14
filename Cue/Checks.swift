#if DEBUG
    import Foundation

    @MainActor enum Checks {
        static func require(_ truth: Bool, _ what: String) throws {
            if !truth { throw CueError("Check failed: " + what) }
        }
        private static func measure(_ w: Workspace, _ day: String) throws {
            var resolve = [Double]()
            var context = [Double]()
            var active = 0
            for i in 0..<600 {
                let at = Day.at(day, 8).addingTimeInterval(Double(i) * 60)
                let start = ProcessInfo.processInfo.systemUptime
                let sample = Moment.resolve(w, at: at)
                resolve.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
                if sample.glowing { active += 1 }
                let launch = ProcessInfo.processInfo.systemUptime
                _ = w.slots(day, now: at)
                _ = w.forReview(.init(kind: .day, targetDate: day))
                context.append((ProcessInfo.processInfo.systemUptime - launch) * 1000)
            }
            try require(active == 420, "ten-hour wall-clock replay")
            func stats(_ name: String, _ samples: [Double]) {
                let times = samples.sorted()
                print(
                    String(
                        format: "%@ p50 %.3f ms p95 %.3f ms", name, times[times.count / 2],
                        times[95 * times.count / 100]))
            }
            stats("Resolve cue", resolve)
            stats("Local slots and review", context)
        }
        private static func projects() throws {
            let date = "2026-12-14"
            var list = Portfolio(today: date)
            let sample = CueProject.example
            try require(
                list.active.count == 1 && list.selected?.name == "Gleam" && list.selected?.notes.isEmpty == true,
                "no sample observations in the workspace")
            let paths = [ProjectPart.experience, .realization].compactMap { $0.endpoints.first { $0 == .product } }
            try require(
                paths.count == 2 && Set(paths).count == 1 && !sample.note(.product).detail.isEmpty,
                "shared Product")
            let cue = CueProject(name: "Cue", cadenceDays: 14, firstDue: CueProject.saturday(date, cadence: 14))
            try require(
                cue.due(on: date) == "2026-12-26" && cue.due(on: "2026-12-21") == "2026-12-26"
                    && cue.due(on: "2026-12-27") == "2027-01-09", "fortnight survives its middle Saturday")
            try list.save(cue)
            for n in 3...5 { try list.save(CueProject(name: "Project \(n)", firstDue: cue.firstDue)) }
            let before = list
            do {
                try list.save(CueProject(name: "Overflow", firstDue: cue.firstDue))
            } catch {}
            try require(list == before && list.active.count == 5, "five active projects")
            var archived = cue
            archived.archived = true
            try list.save(archived)
            var w = Workspace()
            w.portfolio = list
            let saved = try JSON.decode(Workspace.self, JSON.encode(w))
            try require(
                saved.portfolio == list && list.active.count == 4 && w.blocks.isEmpty && w.journal.isEmpty,
                "archive retains project and never writes a plan")
            print("PASS Projects, one shared Product, two Mondays, five slots, archive and reload")
        }
        static func run() async throws {
            try projects()
            let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            let source = try String(contentsOf: folder.appendingPathComponent("spec-chat.md"), encoding: .utf8)
            let examples = source.components(separatedBy: "\u{60}\u{60}\u{60}json\n").dropFirst()
                .compactMap { $0.components(separatedBy: "\n\u{60}\u{60}\u{60}").first?.data(using: .utf8) }
            try require(examples.count == 2, "contract examples")
            let draft = try JSON.decode(DayDraft.self, examples[0])
            let confirmation = try JSON.decode(Confirmation.self, examples[1])
            try require(
                draft.planRevision == confirmation.baseRevision
                    && draft.blocks[0].calendarEventId == confirmation.calendarChanges.first?.calendarEventId,
                "identity")
            var w = Workspace()
            let friday = draft.targetDate
            w.revision = 8
            w.preferences.calendar = "fixture"
            w.blocks[draft.blocks[0].id] = draft.blocks[0]
            var placed = draft.blocks[0]
            placed.placement = confirmation.calendarChanges[0].placement
            w.issues["RSVP-18"] = Issue(id: "RSVP-18", title: "Restore saved count")
            w.drafts[placed.id] = placed
            var suggestion = draft.blocks[1]
            suggestion.sourceDate = friday
            w.drafts[suggestion.id] = suggestion
            let r = w.forReview(.init(kind: .day, targetDate: friday))
            try require(
                r.command.calendarChanges == confirmation.calendarChanges, "one conversion, no implicit event")
            try w.approve(r, at: Day.at(friday, 9))
            try require(w.journal.count == 1 && w.journal.first?.block == placed, "one scheduled update")
            w.blocks[placed.id] = placed
            w.journal[0].status = .verified
            w.finishBatch(r.id, at: Day.at(friday, 9))
            try require(w.blocks.count == 1 && w.blocks[placed.id]?.calendarEventId == "event18", "same event")
            try require(w.drafts[suggestion.id] != nil, "unplaced draft remains")
            try require(w.forReview(.init(kind: .day, targetDate: friday)).count == 0, "no repeated writes")
            print("PASS contract and confirmation")
            let expected: [(Int, Hue)] = [
                (0, .blue), (27, .blue), (30, .yellow), (48, .orange), (60, .red), (78, .red),
            ]
            let (fixture, now) = Fixtures.example()
            for (minute, hue) in expected {
                let m = Moment.resolve(fixture, at: Day.at(friday, 11).addingTimeInterval(Double(minute) * 60))
                try require(m.glowing && Hue.elapsed(m.fraction) == hue, "glow at minute \(minute)")
            }
            let m = Planner(data: fixture, now: now)
            m.go(.reflect)
            m.setNotes("It worked on the original device only.")
            m.previewOrCommit()
            try require(m.reflection.preview != nil && m.data.editions.isEmpty, "preview first")
            m.setNotes("Another attempt")
            try require(m.reflection.preview == nil, "drop stale preview")
            m.reflect()
            m.previewOrCommit()
            try require(m.data.editions.count == 2 && m.data.editions.last?.version == 1, "one research edition")
            try require(Moment.resolve(m.data, at: now).mode == .between, "edge clears after completion")
            try require(
                Moment.resolve(m.data, at: Day.at(friday, 14)).block.title == "Restore the saved count",
                "next start")
            let (execution, when) = Fixtures.example(type: .execution, elapsed: 18)
            var x = execution
            try x.finish(Moment.resolve(x, at: when).block, at: when)
            try require(x.issues == execution.issues, "Done never closes tickets")
            print("PASS timeline, reflection and Done")
            let tuesday = Day.plus(friday, -3)
            let planner = Planner(data: Workspace(), now: Day.at(tuesday, 9))
            try planner.saveDirection(tuesday, direction: "Weekly outcome", sources: "")
            planner.go(.week)
            planner.proposeWeek()
            try require(
                planner.review.days.count == 4 && planner.review.blocks.isEmpty, "four milestones without bookings"
            )
            try require(planner.day.types == [.research, .planning], "Tuesday")
            var cycle = [String: Issue]()
            cycle["1"] = Issue(id: "1", title: "first", blockedBy: ["2"])
            cycle["2"] = Issue(id: "2", title: "second", blockedBy: ["1"])
            try require((try? Workspace.validateIssues(cycle)) == nil, "cycles")
            print("PASS week and dependencies")
            let thursday = Day.plus(friday, -1)
            var advance = Workspace()
            advance.days[friday] = fixture.days[friday]
            advance.issues = fixture.issues
            advance.draftDays[friday] = fixture.days[friday]
            advance.busy = [
                Busy(placement: .timed(Day.at(friday, 10))),
                Busy(placement: .timed(Day.at(friday, 12), minutes: 120)),
            ]
            advance.preferences.calendar = "connected"
            advance.preferences.project = "project"
            let weeklyIssue = Issue(title: "Still preparing Friday", milestoneDate: friday)
            advance.stageIssue(weeklyIssue, daily: false)
            let thursdayReview = advance.forReview(.init(kind: .day, targetDate: friday))
            try advance.approve(thursdayReview, at: Day.at(thursday, 15))
            try require(
                advance.journal.isEmpty && advance.draftIssues[weeklyIssue.id] != nil,
                "personal choices never submit weekly changes")
            advance.draftIssues = [:]
            advance.preferences.calendar = ""
            advance.preferences.project = ""
            let persisted = try JSON.decode(Workspace.self, JSON.encode(advance))
            let fridayAM = Planner(data: persisted, now: Day.at(friday, 9))
            fridayAM.open(.plan(.init(kind: .day, targetDate: friday)), from: .morning(friday))
            try require(
                fridayAM.work.map(\.start) == [Day.at(friday, 11), Day.at(friday, 14), Day.at(friday, 16)],
                "Friday hours from Thursday choices")
            try require(
                fridayAM.work.map(\.issueIDs) == [["RSVP-14"], ["RSVP-18"], ["RSVP-14", "RSVP-18"]],
                "predecessor before dependent then integration")
            fridayAM.confirm(fridayAM.review)
            try require(
                fridayAM.review.count == 0 && fridayAM.data.morningDone.contains(friday),
                "Keep reuses confirmed schedule")
            print("PASS Thursday selection → Friday proposal → confirmed hours")
            try measure(fridayAM.data, friday)
            let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: path) }
            do {
                let disk = try Storage(at: path)
                try disk.save(fixture)
                for edition in m.data.editions {
                    try disk.commit(edition)
                    try disk.commit(edition)
                }
            }
            do {
                let disk = try Storage(at: path)
                let recovered = try disk.load()
                try require(
                    recovered.editions.count == 2 && recovered.editions.last?.version == 1,
                    "restore immutable edition")
                try require(Moment.resolve(recovered, at: now).mode == .between, "repair missing Done")
                try disk.save(recovered)
                let again = try disk.load()
                try require(again == recovered, "stable restart")
            }
            print("PASS SQLite restart and lost-ack edition recovery")
            try await providers()
            try await oauth()
            if let mock = ProcessInfo.processInfo.environment["CUE_MOCK_HOST"] {
                for host in AssistantHost.allCases {
                    let local = Planner(data: fixture, now: now)
                    local.data.preferences.assistant = true
                    local.data.preferences.assistantHost = host
                    local.data.preferences.codexExecutable = mock
                    local.data.preferences.executable = mock
                    local.askAssistant("prepareDay")
                    while local.generating { try await Task.sleep(nanoseconds: 50_000_000) }
                    try require(
                        local.data.drafts.values.contains(where: { $0.title == "Test a local handoff" }),
                        local.error ?? "draft handoff")
                    try require(local.review.count == 0, "assistant proposals do not authorize writes")
                    local.go(.reflect)
                    local.setNotes("A synthetic account")
                    local.askAssistant("reflect")
                    while local.generating { try await Task.sleep(nanoseconds: 50_000_000) }
                    try require(local.reflection.preview?.spec == "# Next spec\nGoal.", local.error ?? "pair")
                    try require(
                        local.data.journal.isEmpty && local.data.editions.isEmpty, "reflect has no side effects")
                    print("PASS", host.title, "isolated subprocess, scoped draft and reflection replies")
                }
            }
        }
    }
#endif
