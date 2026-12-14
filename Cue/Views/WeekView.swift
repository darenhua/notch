import SwiftUI

struct WeekView: View {
    @EnvironmentObject private var m: Planner
    @State private var editing = false
    @State private var direction = ""
    @State private var materials = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Caption("Saturday outcome")
                        if let latest = m.data.latest(m.selected) { Tag(latest.folder, .sky) }
                        Spacer()
                        if !editing {
                            Tap("Edit", "pencil", .quiet, size: 25) { editDirection() }
                        }
                    }
                    if editing {
                        TextField(
                            "What will someone be able to do by Saturday?", text: $direction, axis: .vertical
                        )
                        .lineLimit(1...3).cueInput()
                        TextField("Source links, a brief or earlier decisions", text: $materials, axis: .vertical)
                            .lineLimit(2...5).cueInput()
                        HStack {
                            Tap("Cancel", nil, .quiet) { editing = false }
                            Spacer()
                            Tap("Save direction", nil, .primary) {
                                do {
                                    try m.saveDirection(m.selected, direction: direction, sources: materials)
                                    editing = false
                                } catch { m.error = error.localizedDescription }
                            }.disabled(direction.clean.isEmpty)
                        }
                    } else if let goal = m.info.direction.nonempty {
                        Text(goal).font(.system(size: 20, weight: .semibold)).textSelection(.enabled)
                        if let sources = m.info.sources.nonempty { Note(sources, "link").lineLimit(3) }
                        if let latest = m.data.latest(m.selected), latest.version > 0 {
                            Button {
                                m.editionID = latest.id
                                m.go(.history)
                            } label: {
                                Label("Read latest spec  ·  " + latest.title, systemImage: "doc.text")
                            }.buttonStyle(.plain).foregroundStyle(Color.sky)
                        }
                    } else {
                        Text("What should be possible by Saturday?").font(.system(size: 19, weight: .semibold))
                        Tap("Set direction", "flag", .primary) { editDirection() }
                    }
                }.surface()
                ForEach(m.data.headingConflicts.keys.sorted(), id: \.self) { date in
                    let remote = m.data.headingConflicts[date] ?? date
                    VStack(alignment: .leading, spacing: 10) {
                        Tag("Milestone dates disagree", .peach)
                        Text(m.data.day(date).milestone.title).fontWeight(.semibold)
                        HStack {
                            Tap("Calendar · " + Day.short(date)) { m.resolveHeading(from: date, to: date) }
                            Tap("Linear · " + Day.short(remote)) { m.resolveHeading(from: date, to: remote) }
                        }
                    }.surface()
                }
                if !m.reasoning.isEmpty { Note(m.reasoning, "sparkles") }
                HStack {
                    Caption("Delivery plan")
                    Spacer()
                    Note(m.data.preferences.projectName.nonempty ?? "Local project", "square.stack.3d.up")
                }
                ForEach(Day.week(m.selected), id: \.self) { d in
                    WeekRow(day: m.data.day(d))
                }
                let unused = m.data.tickets.values.filter { $0.milestoneDate == nil && !$0.closed }.sorted {
                    $0.label < $1.label
                }
                if !unused.isEmpty {
                    Caption("Unassigned work")
                    ForEach(unused) { i in IssueRow(issue: i) }
                }
            }.padding(.horizontal, 26).padding(.bottom, 24)
        }.dropArea(.viewport).schedulingSurface().onChange(of: m.week) { _, _ in editing = false }
    }
    private func editDirection() {
        direction = m.info.direction
        materials = m.info.sources
        editing = true
    }
}

struct WeekRow: View {
    @EnvironmentObject private var m: Planner
    let day: DayPlan
    private var issues: [Issue] {
        m.data.tickets.values.filter { $0.milestoneDate == day.date }.sorted {
            if $0.blockedBy.count != $1.blockedBy.count { return $0.blockedBy.count < $1.blockedBy.count }
            return $0.label < $1.label
        }
    }
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            Button {
                m.go(.day, date: day.date)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Day.date(day.date).formatted(.dateTime.weekday(.abbreviated).day())).font(
                        .system(size: 15, weight: .semibold)
                    )
                    .foregroundStyle(day.date == m.today ? Color.sky : Color.ink)
                    ForEach(day.types) { t in Text(t.name).font(.system(size: 11)).foregroundStyle(t.tint) }
                }.frame(width: 82, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Open day")
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button {
                        m.sheet = .milestone(day)
                    } label: {
                        HStack(spacing: 9) {
                            Text(day.milestone.title.nonempty ?? "Add milestone").font(
                                .system(size: 15, weight: .semibold)
                            )
                            .foregroundStyle(day.milestone.title.isEmpty ? Color.sub : .ink)
                            .multilineTextAlignment(.leading)
                            Image(systemName: "pencil").font(.system(size: 12)).foregroundStyle(Color.muted)
                        }
                    }.buttonStyle(.plain)
                    if m.data.draftDays[day.date] != nil { Tag("Draft", .sky) }
                    Spacer()
                    Tap("Issue", "plus", .quiet, size: 24) {
                        m.sheet = .issue(Issue(title: "", milestoneDate: day.date))
                    }
                }
                if let done = day.milestone.integration?.nonempty { Note(done, "checkmark.circle") }
                ForEach(issues) { i in
                    Rule()
                    IssueRow(issue: i)
                }
                let work = m.data.work(day.date)
                if !work.isEmpty {
                    ForEach(work) { b in
                        Button {
                            m.sheet = .block(b)
                        } label: {
                            HStack {
                                Image(systemName: b.type.icon).foregroundStyle(b.type.tint)
                                Text(b.title).lineLimit(1)
                                Spacer()
                                Text(b.placement.label).foregroundStyle(Color.sub)
                            }.font(.system(size: 12)).padding(8).background(
                                Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(.plain).movable(b)
                    }
                }
            }
        }.surface().dropArea(.anyTime(day.date))
    }
}

struct IssueRow: View {
    @EnvironmentObject private var m: Planner
    let issue: Issue
    var body: some View {
        HStack {
            Button {
                m.sheet = .issue(issue)
            } label: {
                HStack(spacing: 10) {
                    Text(issue.key.nonempty ?? "New").font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.sub)
                    Text(issue.title).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer()
                    if let name = issue.owner.nonempty {
                        Text(m.owners[name] ?? name).font(.system(size: 11)).lineLimit(1).foregroundStyle(
                            Color.sub)
                    }
                    let deps = m.data.blockers(issue)
                    if !deps.isEmpty {
                        Tag("After " + deps.joined(separator: ", "), .peach)
                    } else {
                        Tag(issue.status, issue.closed ? .mintCue : .sub)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).movable(issue)
            if let url = issue.url.webURL { Link(destination: url) { Image(systemName: "arrow.up.right") } }
        }
    }
}
