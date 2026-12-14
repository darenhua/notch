import SwiftUI

struct ProjectPicker: View {
    @EnvironmentObject var m: Planner
    var body: some View {
        let list = m.portfolio
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Caption("Active  \(list.active.count)/\(Portfolio.limit)")
                Spacer()
                Tap("", "plus", .quiet, size: 26) { m.newProject() }
                    .disabled(list.active.count >= Portfolio.limit).help("New project").accessibilityLabel(
                        "New project")
            }.padding(.leading, 9)
            ForEach(list.active) { project in
                let current = list.selected?.id == project.id && !m.sampleProject
                Button {
                    var copy = list
                    copy.selectedID = project.id
                    m.data.portfolio = copy
                    m.sampleProject = false
                } label: {
                    HStack(spacing: 9) {
                        Circle().fill(current ? Color.sky : Color.sub.opacity(0.38)).frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(project.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                            Text(
                                "\(project.cadenceDays == 7 ? "Weekly" : "2 weeks") · \(Day.short(project.due(on: m.today)))"
                            )
                            .font(.system(size: 10.5)).foregroundStyle(Color.sub).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 10).frame(height: 46)
                        .background(
                            current ? Color.sky.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 9)
                        )
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(current ? .isSelected : [])
            }
            if list.projects.contains(where: \.archived) {
                Menu {
                    ForEach(list.projects.filter(\.archived)) { project in
                        Button("Restore " + project.name) {
                            var p = project
                            p.archived = false
                            m.saveProject(p)
                        }.disabled(list.active.count >= Portfolio.limit)
                    }
                } label: {
                    Label("Archive", systemImage: "archivebox")
                }.padding(.horizontal, 7)
            }
        }.padding(.top, 8)
    }
}

struct ProjectsView: View {
    @EnvironmentObject var m: Planner
    var body: some View {
        let project = m.sampleProject ? CueProject.example : m.portfolio.selected
        if let project {
            ProjectDetail(project: project, sample: m.sampleProject).id(project.id)
        } else {
            ContentUnavailableView {
                Label("No active projects", systemImage: "triangle")
            } description: {
                Text("Restore an archived project or start with a new idea.")
            } actions: {
                Tap("New project", "plus", .primary) { m.newProject() }
            }
        }
    }
}

struct ProjectDetail: View {
    @EnvironmentObject var m: Planner
    let project: CueProject
    let sample: Bool
    @State private var path: [ProjectPart] = []
    @State private var outline = false
    @State private var compact = false
    private var part: ProjectPart { path.last ?? .root }
    private var note: ProjectNote { project.note(part) }

    var body: some View {
        let due = sample ? project.firstDue : project.due(on: m.today)
        VStack(spacing: 17) {
            HStack(alignment: .center, spacing: 10) {
                Text(project.name).font(.system(size: 22, weight: .semibold)).tracking(-0.5).lineLimit(1)
                Tag(project.cadence, .lilac)
                if sample { Tag("Read-only example", .peach) }
                Spacer(minLength: 4)
                Label("Due " + Day.short(due), systemImage: "calendar")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.sub)
                if !sample { Tap("Edit", "pencil", .quiet) { m.sheet = .project(project, nil) } }
            }
            GeometryReader { geo in
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(
                                    project.objective.nonempty ?? project.intent.nonempty
                                        ?? "Set a release objective"
                                )
                                .font(.system(size: 19, weight: .semibold)).tracking(-0.3).lineLimit(3)
                                if !project.intent.isEmpty && !project.objective.isEmpty {
                                    Text(project.intent).lineLimit(2).font(.system(size: 12)).foregroundStyle(
                                        Color.sub)
                                } else if project.objective.isEmpty {
                                    Text("Choose one change you can check by \(Day.weekday(due)).")
                                        .font(.system(size: 12)).foregroundStyle(Color.sub)
                                }
                            }
                            Spacer(minLength: 8)
                            Tap("", outline ? "triangle" : "list.bullet", .soft, size: 28) { outline.toggle() }
                                .disabled(compact).opacity(compact ? 0 : 1)
                                .help(outline ? "Show triangle" : "Show outline")
                                .accessibilityLabel(outline ? "Show triangle" : "Show outline")
                        }.padding(20)
                        Rule()
                        GeometryReader { map in
                            let narrow = map.size.height < 355 || map.size.width < 405
                            Group {
                                if outline || narrow {
                                    ScrollView {
                                        VStack(spacing: 4) {
                                            ForEach(ProjectPart.allCases) { link($0, reset: true) }
                                        }.padding(14)
                                    }
                                } else {
                                    ProjectTriangle(
                                        project: project, selected: part,
                                        gaps: sample ? [.experience] : [], supported: sample ? [.realization] : []
                                    ) {
                                        path = $0 == .root ? [] : [$0]
                                    }
                                }
                            }.onChange(of: narrow, initial: true) { _, value in compact = value }
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(Color(hex: 0x191B21)).clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.hairline))
                    inspector.frame(width: max(268, min(342, geo.size.width * 0.332)))
                }
            }
        }.padding(.horizontal, 26).padding(.bottom, 26)
    }

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack(spacing: 8) {
                    if part != .root {
                        Tap("", "chevron.left", .quiet, size: 26) { _ = path.popLast() }
                            .accessibilityLabel("Back")
                    }
                    Caption(path.dropLast().last?.label ?? (part == .root ? "This release" : project.name))
                    Spacer()
                    if part != .root {
                        Tap("", "house", .quiet, size: 26) { path = [] }.accessibilityLabel("Overview")
                    }
                }
                if part != .root {
                    Label(part.label, systemImage: part.icon).font(.system(size: 14, weight: .medium))
                        .foregroundStyle(part.accent)
                }
                Text(part == .root && note.finding.nonempty != nil ? note.finding : part.question)
                    .font(.system(size: 21, weight: .semibold)).tracking(-0.5).fixedSize(
                        horizontal: false, vertical: true)
                if part != .root, let finding = note.finding.nonempty {
                    Text(finding).font(.system(size: 15, weight: .medium)).foregroundStyle(part.accent)
                }
                Text(note.detail.nonempty ?? part.hint).font(.system(size: 13)).lineSpacing(4)
                    .foregroundStyle(Color.sub).fixedSize(horizontal: false, vertical: true).textSelection(
                        .enabled)
                if !sample {
                    Tap(
                        part == .root
                            ? (project.objective.isEmpty ? "Set objective" : "Edit objective")
                            : (note == ProjectNote() ? "Add a finding" : "Edit finding"), "pencil", .primary
                    ) {
                        m.sheet = .project(project, part == .root ? nil : part)
                    }
                }
                Rule()
                Caption(part == .root ? "Explore" : part.endpoints.isEmpty ? "Used by" : "Uses")
                VStack(spacing: 7) {
                    ForEach(part.related) { link($0, reset: false) }
                }
                if sample {
                    Tap("Back to my projects", "arrow.left", .quiet) { m.sampleProject = false }
                } else {
                    Rule()
                    Tap("Open week", "calendar", .quiet) {
                        m.go(.week, date: Day.index(m.today) == 6 ? Day.plus(m.today, 1) : m.today)
                    }
                }
            }.padding(19).frame(maxWidth: .infinity, alignment: .topLeading)
        }.background(Color.rail, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.hairline)).id(path)
    }
    private func link(_ p: ProjectPart, reset: Bool) -> some View {
        Button {
            if p == .root {
                path = []
            } else if reset {
                path = [p]
            } else if let i = path.firstIndex(of: p) {
                path = Array(path.prefix(i + 1))
            } else {
                path.append(p)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: p.icon).frame(width: 21).foregroundStyle(p.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.label).font(.system(size: 13, weight: .medium))
                    Text(project.mapLabel(p)).font(.system(size: 11)).foregroundStyle(
                        Color.sub
                    ).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(Color.sub)
            }.padding(.horizontal, 11).frame(height: 51).background(
                Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9)
            )
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct ProjectEditor: View {
    @EnvironmentObject var m: Planner
    @State var project: CueProject
    let part: ProjectPart?
    @State private var note: ProjectNote
    @State private var confirmArchive = false
    private var creating: Bool { !m.portfolio.projects.contains { $0.id == project.id } }
    init(project: CueProject, part: ProjectPart?) {
        _project = State(initialValue: project)
        _note = State(initialValue: project.note(part ?? .root))
        self.part = part
    }

    var body: some View {
        SheetTitle(part?.label ?? (creating ? "New project" : "Edit project"))
        if let part {
            Text(part.question).font(.headline)
            FormRow("Finding · leave blank if unknown") {
                TextField("Short label on the map", text: $note.finding).cueInput()
            }
            FormRow("Notes and evidence") { TextEditor(text: $note.detail).editor(142) }
            Note(part.hint)
        } else {
            FormRow("Project") { TextField("Project name", text: $project.name).cueInput() }
            FormRow("Why it matters") {
                TextField("What do you want to change?", text: $project.intent, axis: .vertical).lineLimit(1...3)
                    .cueInput()
            }
            FormRow("Release objective") {
                TextField("What will you finish?", text: $project.objective, axis: .vertical).lineLimit(1...3)
                    .cueInput()
            }
            HStack {
                Picker("Cadence", selection: $project.cadenceDays) {
                    Text("Weekly").tag(7)
                    Text("Every other week").tag(14)
                }.frame(maxWidth: 248)
                Spacer()
                DatePicker(
                    "Due",
                    selection: Binding(
                        get: { Day.date(project.firstDue) }, set: { project.firstDue = Day.key($0) }),
                    displayedComponents: .date)
            }.onChange(of: project.cadenceDays) { before, after in
                if creating && project.firstDue == CueProject.saturday(m.today, cadence: before) {
                    project.firstDue = CueProject.saturday(m.today, cadence: after)
                }
            }
            let due = project.due(on: m.today)
            Note(
                "Next releases · \(Day.short(due)) and \(Day.short(Day.plus(due, project.cadenceDays)))",
                "calendar")
        }
        HStack {
            if part == nil && !creating {
                Tap("Archive", "archivebox", .quiet) { confirmArchive = true }
                    .confirmationDialog("Archive \(project.name)?", isPresented: $confirmArchive) {
                        Button("Archive project") {
                            project.archived = true
                            m.saveProject(project)
                        }
                    } message: {
                        Text("Keep the notes and free a slot. Calendar blocks stay in place.")
                    }
            }
            Spacer()
            Tap("Cancel", nil, .quiet) { m.sheet = nil }.keyboardShortcut(.cancelAction)
            Tap(creating ? "Add project" : "Save", nil, .primary) {
                if let part {
                    let entry = ProjectNote(finding: note.finding.clean, detail: note.detail.clean)
                    project.notes[part.id] = entry == ProjectNote() ? nil : entry
                }
                m.saveProject(project)
            }.disabled(
                project.name.clean.isEmpty
                    || (part != nil && note.finding.count > 42)
            ).keyboardShortcut(.defaultAction)
        }
        if part != nil && note.finding.count > 42 { Note("Shorten the map label to 42 characters.") }
    }
}
