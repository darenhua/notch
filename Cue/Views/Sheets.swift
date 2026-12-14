import SwiftUI

struct SheetView: View {
    @ObservedObject var model: Planner
    let sheet: Sheet
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch sheet {
            case .changed(let item, let fresh): VersionReview(item: item, fresh: fresh)
            case .project(let p, let part): ProjectEditor(project: p, part: part)
            case .block(let b): BlockEditor(initial: b)
            case .issue(let i): IssueEditor(issue: i)
            case .milestone(let d): MilestoneEditor(day: d)
            case .review(let r): ReviewView(review: r)
            case .overlap(let a, let b, let issue): Displacement(moving: a, current: b, issue: issue)
            case .welcome: Welcome()
            case .help: HelpView()
            }
        }.padding(26).frame(width: 566).background(Color.bg).foregroundStyle(Color.ink)
            .alert("Cue", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } }))
        {
            Button("OK") { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
    }
}
struct SheetTitle: View {
    @EnvironmentObject var m: Planner
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        HStack {
            Text(title).font(.system(size: 21, weight: .semibold)).tracking(-0.4)
            Spacer()
            Tap("", "xmark", .quiet, size: 26) { m.sheet = nil }.keyboardShortcut(.cancelAction).help("Close")
        }
    }
}
struct Welcome: View {
    @EnvironmentObject private var m: Planner
    @State private var intent = ""
    @State private var autoLogin = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                CueMark().frame(width: 36, height: 36)
                Text("Cue").font(.system(size: 26, weight: .semibold)).tracking(-0.8)
            }
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 16).fill(
                    LinearGradient(
                        colors: [Color(hex: 0x263D66), Color(hex: 0x171C2D), Color(hex: 0x221F32)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16).strokeBorder(
                        LinearGradient(
                            colors: [.sky, .lilac, .mintCue], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 3
                    ).blur(radius: 5))
                VStack(spacing: 10) {
                    Capsule().fill(.black).frame(width: 148, height: 23).offset(y: -8)
                    Text("Your next hour, at a glance.").font(.system(size: 23, weight: .semibold))
                    Text(
                        "Hover over the notch to see your current block.\nThe screen edge changes color as time passes."
                    )
                    .font(.system(size: 13)).foregroundStyle(Color.ink.opacity(0.8)).lineSpacing(3)
                    .multilineTextAlignment(.center)
                    HStack(spacing: 8) {
                        ForEach([Hue.blue, .yellow, .orange, .red], id: \.intensity) { h in
                            Circle().fill(Color(rgb: h.accent)).frame(width: 7, height: 7)
                        }
                    }.padding(.top, 6)
                }
            }.frame(height: 163).clipShape(RoundedRectangle(cornerRadius: 16))
            FormRow("What do you want to finish by Saturday?") {
                TextField("Weekly direction  ·  optional", text: $intent, axis: .vertical).lineLimit(1...3)
                    .cueInput()
            }
            Toggle("Open Cue when I log in", isOn: $autoLogin).toggleStyle(.switch)
            Note(
                "Start on this Mac. Connect a calendar, project or assistant later in Settings. Cue stays in the menu bar when the window closes.",
                "lock")
            HStack {
                Tap("Settings", nil, .quiet) { finish(.settings) }
                Tap(
                    m.previewing ? "Stop preview" : "Preview edge", m.previewing ? "stop.fill" : "play.fill", .soft
                ) { m.onPreview?() }
                Spacer()
                Tap(
                    intent.nonempty != nil && Day.index(m.today) == 6 ? "Plan Monday" : "Open my day",
                    "arrow.right", .primary, size: 37
                ) { finish(.day) }.keyboardShortcut(.defaultAction)
            }
        }
    }
    private func finish(_ page: Page) {
        do {
            if let input = intent.nonempty {
                let firstDay = Day.index(m.today) == 6 ? Day.plus(m.today, 1) : m.today
                try m.saveDirection(firstDay, direction: input, sources: "")
                m.selected = firstDay
            }
            if autoLogin { m.onLogin?(true) }
            m.data.acknowledged = true
            m.sheet = nil
            m.go(page)
            if page == .day && intent.nonempty != nil { m.suggest(auto: true) }
        } catch { m.error = error.localizedDescription }
    }
}

struct HelpView: View {
    @EnvironmentObject private var m: Planner
    var body: some View {
        SheetTitle("Using Cue")
        Note(
            "Hover to reveal the notch. Click the panel to pin it. Click outside to close it. Right-click the notch for quick actions.",
            "cursorarrow")
        Note(
            "The edge moves from blue to yellow halfway through, turns orange at 80% and pulses red at the deadline. Done clears the current reminder.",
            "clock")
        Note(
            "Drag a block onto an hour, or leave it in Any time. Suggested blocks stay out of Calendar. Double-click a card to edit it.",
            "calendar")
        Note(
            "Review the changes before confirming. Done on a research block opens a report and spec preview first.",
            "checkmark.circle")
        Note(
            "Close this window to keep working. Use Cue in the menu bar to pause, reopen or quit.",
            "menubar.rectangle")
    }
}
struct BlockEditor: View {
    @EnvironmentObject private var m: Planner
    let initial: Block
    @State private var b: Block
    @State private var date: Date
    @State private var targetDate: Date
    @State private var targetKind: TargetKind
    @State private var timed: Bool
    @State private var links: String
    @State private var makeIssue = false
    @State private var startNow = false
    init(initial: Block) {
        self.initial = initial
        _b = State(initialValue: initial)
        _timed = State(initialValue: initial.placement.kind == .timed)
        _date = State(initialValue: initial.placement.start ?? Day.at(initial.day, 11))
        _targetDate = State(initialValue: Day.date(initial.planningTarget?.targetDate ?? initial.day))
        _targetKind = State(initialValue: initial.planningTarget?.kind ?? .day)
        _links = State(initialValue: initial.links?.joined(separator: "\n") ?? "")
    }
    private var known: Bool { m.data.blocks[b.id] != nil }
    var body: some View {
        SheetTitle(initial.title.isEmpty ? "New block" : "Block details")
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Picker("Type", selection: $b.type) {
                    ForEach(WorkType.allCases) { t in Text(t.name).tag(t) }
                }.labelsHidden().pickerStyle(.segmented).disabled(known)
                FormRow("Action") {
                    TextField("A short verb phrase", text: $b.title).cueInput()
                }
                FormRow(b.type == .execution ? "Intended finish" : "Purpose") {
                    TextField("What should be true by the end?", text: $b.purpose, axis: .vertical).lineLimit(
                        1...3
                    ).cueInput()
                }
                if b.type == .research {
                    FormRow("Trying to learn") {
                        TextField(
                            "What question are you exploring?",
                            text: Binding(get: { b.question ?? "" }, set: { b.question = $0 }), axis: .vertical
                        )
                        .lineLimit(1...3).cueInput()
                    }
                }
                if b.type == .planning {
                    HStack {
                        Picker("Plan", selection: $targetKind) {
                            Text("Day").tag(TargetKind.day)
                            Text("Week").tag(TargetKind.week)
                        }.frame(width: 145)
                        DatePicker("Target", selection: $targetDate, displayedComponents: .date)
                    }
                }
                HStack {
                    Picker("Placement", selection: $timed) {
                        Text("Any time").tag(false)
                        Text("Timed").tag(true)
                    }.frame(width: 190).disabled(startNow)
                    if startNow {
                        Text("Now · 1 hour").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.sky)
                    } else {
                        DatePicker(
                            "", selection: $date, displayedComponents: timed ? [.date, .hourAndMinute] : [.date]
                        ).labelsHidden()
                    }
                    Spacer()
                    if !known {
                        Toggle("Now", isOn: $startNow).onChange(of: startNow) { _, value in
                            if value { timed = true }
                        }
                    }
                }
                FormRow("Working links  ·  one per line") {
                    TextField("https://…", text: $links, axis: .vertical).lineLimit(1...3).cueInput()
                    ForEach(links.components(separatedBy: "\n").compactMap(\.webURL), id: \.self) { url in
                        Link(url.absoluteString, destination: url).lineLimit(1)
                    }
                }
                FormRow("Notes") {
                    TextField(
                        "Evidence, experiments or context",
                        text: Binding(get: { b.notes ?? "" }, set: { b.notes = $0 }), axis: .vertical
                    ).lineLimit(1...4).cueInput()
                }
                if !m.data.tickets.isEmpty {
                    DisclosureGroup("Linked tickets  ·  \(b.issueIDs.count)") {
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(m.data.tickets.values.sorted { $0.label < $1.label }) { i in
                                Toggle(
                                    i.label + "   " + i.title,
                                    isOn: Binding(
                                        get: { b.issueIDs.contains(i.id) },
                                        set: { yes in
                                            if yes {
                                                b.issueIDs.append(i.id)
                                            } else {
                                                b.issueIDs.removeAll { $0 == i.id }
                                            }
                                        })
                                ).lineLimit(1)
                            }
                        }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if b.type == .research {
                    Toggle(
                        m.data.preferences.project.isEmpty
                            ? "Create a linked local issue"
                            : "Create " + m.data.preferences.projectProvider.name + " task", isOn: $makeIssue)
                }
            }.padding(.trailing, 6).disabled(b.isDone)
        }.frame(height: 406)
        HStack {
            if known && !b.isDone {
                if b.type == .research {
                    Tap("Reflect", "sparkles") {
                        m.sheet = nil
                        m.open(.reflect(initial))
                    }
                } else if b.type == .execution {
                    Tap("Done", "checkmark") { m.finish(initial) }
                } else {
                    Tap("Open plan", "arrow.right") {
                        m.sheet = nil
                        m.open(.show(initial))
                    }
                }
            } else if !known && m.data.drafts[b.id] != nil {
                Tap("Remove", nil, .destructive) {
                    m.markEdit()
                    m.data.drafts[b.id] = nil
                    m.sheet = nil
                }
            }
            Spacer()
            if !b.isDone {
                Tap(startNow ? "Review start" : "Save to draft", "checkmark", .primary) { save() }
                    .disabled(b.title.clean.isEmpty).keyboardShortcut(.defaultAction)
            } else {
                Tag("Completed", .mintCue)
            }
        }
    }
    private func save() {
        var item = b
        let list = links.components(separatedBy: "\n").compactMap(\.nonempty)
        guard list.allSatisfy({ $0.webURL != nil }) else {
            m.error = "Use http or https links, one per line."
            return
        }
        item.links = list.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        item.title = item.title.clean
        if item.type == .execution && item.purpose.clean.isEmpty {
            m.error = "Describe the intended finish first."
            return
        }
        item.purpose = item.purpose.nonempty ?? item.question?.nonempty ?? item.title
        item.planningTarget =
            b.type == .planning ? PlanningTarget(kind: targetKind, targetDate: Day.key(targetDate)) : nil
        let placement: Placement =
            startNow
            ? .timed(m.nowSource()) : (timed ? .timed(date, minutes: item.minutes) : .anytime(Day.key(date)))
        if m.data.busy.contains(where: { $0.placement.overlaps(placement) }) {
            m.error = "This time overlaps a meeting. Pick a free hour."
            return
        }
        var linked: Issue?
        if makeIssue {
            let issue = Issue(
                title: item.title, milestoneDate: placement.day, detail: item.question?.nonempty ?? item.purpose)
            linked = issue
            item.issueIDs.append(issue.id)
        }
        m.sheet = nil
        if let d = placement.day, d != m.selected || (m.page != .day && m.page != .week) { m.go(.day, date: d) }
        m.place(item, placement, issue: linked)
        if startNow && m.sheet == nil { m.sheet = .review(m.review) }
    }
}

struct MilestoneEditor: View {
    @EnvironmentObject private var m: Planner
    @State var day: DayPlan
    var body: some View {
        SheetTitle(Day.short(day.date))
        FormRow("Day types  ·  select in order") {
            HStack {
                ForEach(WorkType.allCases) { t in
                    let index = day.types.firstIndex(of: t)
                    Tap((index.map { "\($0+1)  " } ?? "") + t.name, nil, index == nil ? .soft : .primary) {
                        if index != nil { day.types.removeAll { $0 == t } } else { day.types.append(t) }
                    }
                }
            }
        }
        FormRow("Milestone") {
            TextField("One deliverable for this day", text: $day.milestone.title, axis: .vertical).lineLimit(1...4)
                .cueInput()
        }
        FormRow("Integration check") {
            TextField(
                "How will you know the pieces work together?",
                text: Binding(get: { day.milestone.integration ?? "" }, set: { day.milestone.integration = $0 }),
                axis: .vertical
            )
            .lineLimit(2...4).cueInput()
        }
        Note("A milestone sets direction. Only confirmed blocks reserve time.")
        HStack {
            Spacer()
            Tap("Save to draft", "checkmark", .primary) {
                m.markEdit()
                m.data.stageDay(day, weekly: m.page == .week)
                m.sheet = nil
            }.disabled(day.types.isEmpty).keyboardShortcut(.defaultAction)
        }
    }
}

struct IssueEditor: View {
    @EnvironmentObject private var m: Planner
    @State var issue: Issue
    var body: some View {
        SheetTitle(issue.key.nonempty ?? "Issue")
        FormRow("Title") { TextField("Name a concrete task", text: $issue.title).cueInput() }
        FormRow("Intended result") {
            TextField("What should this deliver?", text: $issue.detail, axis: .vertical).lineLimit(2...4)
                .cueInput()
        }
        HStack {
            DatePicker(
                "Milestone",
                selection: Binding(
                    get: { Day.date(issue.milestoneDate ?? m.selected) },
                    set: { issue.milestoneDate = Day.key($0) }), displayedComponents: .date)
            Spacer()
            if m.data.preferences.projectProvider.supportsOwners {
                Picker("Owner", selection: $issue.owner) {
                    Text("Unassigned").tag("")
                    if !issue.owner.isEmpty && m.owners[issue.owner] == nil { Text(issue.owner).tag(issue.owner) }
                    ForEach(m.owners.keys.sorted(), id: \.self) { key in Text(m.owners[key] ?? key).tag(key) }
                }.frame(maxWidth: 230)
            }
        }
        Caption("Blocked by")
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                let others = m.data.tickets.values.filter { $0.id != issue.id }.sorted { $0.label < $1.label }
                if others.isEmpty { Note("Add more issues to link dependencies.") }
                ForEach(others) { t in
                    Toggle(
                        t.label + "   " + t.title,
                        isOn: Binding(
                            get: { issue.blockedBy.contains(t.id) },
                            set: { val in
                                if val {
                                    issue.blockedBy.append(t.id)
                                } else {
                                    issue.blockedBy.removeAll { $0 == t.id }
                                }
                            })
                    ).disabled(
                        m.data.preferences.projectProvider.supportsDependencies
                            && m.data.issues[issue.id]?.blockedBy.contains(t.id) == true && issue.remoteID != nil)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 116)
        HStack {
            if let url = issue.url.webURL {
                Link("Open in " + m.data.preferences.projectProvider.name, destination: url)
            }
            Spacer()
            Tap("Save to draft", "checkmark", .primary) {
                var i = issue
                if i.milestoneDate == nil { i.milestoneDate = m.selected }
                do {
                    var all = m.data.tickets
                    all[i.id] = i
                    try Workspace.validateIssues(all)
                    m.markEdit()
                    m.data.stageIssue(i, daily: m.page != .week)
                    m.sheet = nil
                    if let d = i.milestoneDate, Day.monday(d) != m.week { m.go(.week, date: d) }
                } catch { m.error = error.localizedDescription }
            }.disabled(issue.title.clean.isEmpty).keyboardShortcut(.defaultAction)
        }
    }
}
struct Displacement: View {
    @EnvironmentObject private var m: Planner
    let moving: Block
    let current: Block
    let issue: Issue?
    var body: some View {
        SheetTitle("Where should the existing block go?")
        Text("“\(moving.title)” overlaps “\(current.title)” at \(moving.placement.label).")
        HStack {
            Tap("Any time today") { m.displace(moving, current, issue: issue, to: .anytime(current.day)) }
            Tap("Tomorrow") { m.displace(moving, current, issue: issue, to: .anytime(Day.plus(current.day, 1))) }
            Menu("Another hour") {
                ForEach(
                    m.data.slots(current.day, now: m.now).filter { !moving.placement.overlaps(.timed($0)) },
                    id: \.self
                ) { date in
                    Button(Day.time(date)) { m.displace(moving, current, issue: issue, to: .timed(date)) }
                }
            }
        }
        Note("Both changes stay in your draft until you confirm.")
    }
}
struct VersionReview: View {
    @EnvironmentObject private var m: Planner
    let item: WriteItem
    let fresh: WriteItem
    var body: some View {
        SheetTitle("Review a changed record")
        Note(
            "The provider changed after your first review. Applying your version retries just this change and releases dependent work."
        )
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                record("Latest saved version", fresh)
                Rule()
                record("Your proposed edit", item)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 250)
        HStack {
            Tap("Back", nil, .quiet) { m.sheet = nil }
            Spacer()
            Tap("Apply my edit", "checkmark", .primary) { m.reapprove(item, current: fresh) }
                .disabled(m.refreshing || m.savingProblem != nil)
        }
    }
    private func record(_ heading: String, _ entry: WriteItem) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Caption(heading)
            Text(entry.title).fontWeight(.semibold)
            if let issue = entry.issue {
                if let date = issue.milestoneDate { Note(Day.short(date)) }
                Note(m.owners[issue.owner] ?? issue.owner.nonempty ?? "Unassigned")
                if let details = issue.detail.nonempty { Note(details) }
                if !issue.blockedBy.isEmpty {
                    Note(
                        "After " + issue.blockedBy.compactMap { m.data.tickets[$0]?.title }.joined(separator: ", ")
                    )
                }
            } else if let day = entry.day {
                Note(Day.short(day.date))
                if let criteria = day.milestone.integration?.nonempty { Note(criteria) }
            }
        }
    }
}
struct ReviewView: View {
    @EnvironmentObject private var m: Planner
    let review: Review
    private var problem: String? {
        do {
            try m.data.validate(review)
            return nil
        } catch { return error.localizedDescription }
    }
    var body: some View {
        let prefs = m.data.preferences
        SheetTitle("Review your \(review.target.kind.rawValue)")
        Note(
            review.count == 0
                ? "Keep the existing plan, even if the day is empty. No new events or issues will be created."
                : "Only the changes below will be applied. Unplaced suggestions stay in your draft.")
        if review.count > 0 {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(review.days) { d in
                        Caption(Day.short(d.date))
                        Text(d.milestone.title.nonempty ?? "Day preferences").fontWeight(.semibold)
                        Note(d.types.map(\.name).joined(separator: " + ") + " · \(d.picked.count) selected")
                        if !d.milestone.title.isEmpty
                            && (d.milestone != m.data.days[d.date]?.milestone
                                || m.data.movedHeadings?[d.date] != nil
                                || (review.target.kind == .week && !prefs.calendar.isEmpty
                                    && d.milestone.calendarEventId == nil)
                                || (review.target.kind == .week && !prefs.project.isEmpty
                                    && prefs.projectProvider.supportsMilestones
                                    && d.milestone.projectMilestoneID == nil))
                        {
                            Note(
                                "Day heading · " + (prefs.calendarName.nonempty ?? "This Mac")
                                    + (review.target.kind == .week && !prefs.project.isEmpty
                                        && prefs.projectProvider.supportsMilestones
                                        ? " · " + prefs.projectProvider.name + " milestone" : ""))
                        }
                    }
                    ForEach(review.blocks) { b in
                        Rule()
                        Text(b.title).fontWeight(.semibold)
                        if let old = review.previous[b.id] {
                            Note(
                                "Previous · " + old.placement.description
                                    + (old.calendarEventId == nil ? " · This Mac" : ""))
                            if old.title != b.title { Note("Previously “" + old.title + "”") }
                        }
                        if let detail = b.purpose.nonempty { Note(detail) }
                        Note(
                            b.placement.description + "  ·  " + (prefs.calendarName.nonempty ?? "This Mac"),
                            "calendar")
                        if !b.issueIDs.isEmpty {
                            Note(
                                b.issueIDs.compactMap { m.data.tickets[$0]?.title }.joined(separator: " · "),
                                "link")
                        }
                    }
                    if !review.issues.isEmpty && prefs.projectProvider == .todoist && prefs.projectBound {
                        Note(
                            "Todoist receives tasks, descriptions and due dates. Cue keeps the milestones and blocking relationships on this Mac."
                        )
                    }
                    ForEach(review.issues) { i in
                        Rule()
                        Text(i.title).fontWeight(.semibold)
                        if let detail = i.detail.nonempty { Note(detail) }
                        if i.owner.isEmpty && m.data.issues[i.id]?.owner.nonempty != nil {
                            Note("Remove current assignee")
                        }
                        Note(
                            [
                                prefs.projectName.nonempty ?? "Local issue", i.milestoneDate ?? "",
                                m.owners[i.owner] ?? i.owner,
                            ].filter { !$0.isEmpty }.joined(separator: "  ·  "))
                        if !i.blockedBy.isEmpty {
                            Note(
                                "After "
                                    + i.blockedBy.compactMap { m.data.tickets[$0]?.title }.joined(separator: ", "))
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 5)
            }.frame(height: 308)
        }
        if review.target.kind == .day && review.target.targetDate == m.today && m.now >= Day.at(m.today, 9)
            && m.data.morning(m.today) != nil && review.origin == nil
        {
            Note("Completes today’s Plan my day reminder once saved.", "checkmark.circle")
        }
        if let b = review.origin { Note("Finishes “\(b.title)” after saving.", "checkmark.circle") }
        if let error = problem { Text(error).font(.system(size: 12)).foregroundStyle(Color.peach) }
        HStack {
            Tap("Back", nil, .quiet) { m.sheet = nil }
            Spacer()
            Tap("Confirm", "checkmark", .primary, size: 35) { m.confirm(review) }.disabled(
                problem != nil || m.savingProblem != nil
            ).keyboardShortcut(.defaultAction)
        }
    }
}
