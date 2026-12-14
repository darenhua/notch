import SwiftUI

struct DayView: View {
    @EnvironmentObject private var m: Planner
    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 7) {
                ForEach(Day.week(m.selected), id: \.self) { d in
                    Button {
                        m.go(.day, date: d)
                    } label: {
                        let active = m.selected == d
                        HStack(spacing: 6) {
                            Text(Day.date(d).formatted(.dateTime.weekday(.abbreviated))).foregroundStyle(
                                active ? Color.ink : Color.sub)
                            Text(Day.date(d).formatted(.dateTime.day())).fontWeight(.semibold)
                                .foregroundStyle(m.today == d ? Color.sky : .ink)
                            if m.data.work(d).contains(where: { $0.placement.kind == .timed && !$0.isDone }) {
                                Circle().fill(active ? Color.sky : Color.muted).frame(width: 4, height: 4)
                            }
                        }.font(.system(size: 12)).frame(maxWidth: .infinity).frame(height: 37)
                            .background(
                                active ? Color.sky.opacity(0.14) : Color.white.opacity(0.035),
                                in: RoundedRectangle(cornerRadius: 9)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9).strokeBorder(
                                    active ? Color.sky.opacity(0.45) : .clear)
                            )
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).dropArea(.day(d))
                }
            }
            HStack(alignment: .top, spacing: 22) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        milestone
                        conflicts
                        if !m.localBlocks.isEmpty {
                            HStack {
                                Note("Only on this Mac · \(m.localBlocks.count)", "laptopcomputer")
                                Spacer()
                                Tap("Add to Calendar", "calendar.badge.plus", .soft, size: 26) {
                                    m.queueLocalDay()
                                }
                            }.surface(12)
                        }
                        if !m.reasoning.isEmpty { Note(m.reasoning, "sparkles") }
                        let unscheduled = m.work.filter { $0.placement.kind == .date }
                        let suggested = m.work.filter { $0.placement.kind == .suggested }
                        let awaiting = m.unresolved.filter { $0.block?.day == m.selected && $0.kind == .event }
                        if !awaiting.isEmpty {
                            Caption("Awaiting Calendar")
                            ForEach(awaiting) { item in
                                HStack {
                                    Text(item.title)
                                    Spacer()
                                    Tag("Pending", .peach)
                                }
                                Note(item.block?.placement.label ?? "")
                            }
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Caption("Any time  ·  \(unscheduled.count)")
                                Spacer()
                                Tap("", "plus", .quiet, size: 22) { m.add(.execution) }.help(
                                    "Add an untimed block")
                            }
                            ForEach(unscheduled) { BlockCard(block: $0) }
                            if unscheduled.isEmpty {
                                Text("Drop here to keep work without a time")
                                    .font(.system(size: 12)).foregroundStyle(Color.sub)
                                    .frame(maxWidth: .infinity).frame(height: 60)
                                    .background(Color.white.opacity(0.018), in: RoundedRectangle(cornerRadius: 10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10).strokeBorder(
                                            Color.white.opacity(0.16),
                                            style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                            }
                        }.dropArea(.anyTime(m.selected))
                        if !suggested.isEmpty {
                            Caption("Suggestions  ·  \(suggested.count)")
                            ForEach(suggested) { BlockCard(block: $0) }
                        } else if m.work.isEmpty && awaiting.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("What would make today count?").font(.system(size: 15, weight: .semibold))
                                Note("Start with one small task. You can give it an hour later.")
                                Tap("Add a block", "plus") { m.add(m.day.types.first ?? .execution) }
                            }.padding(.vertical, 8)
                        }
                        candidateList
                    }.padding(.bottom, 20).padding(.trailing, 2)
                }.frame(minWidth: 285, idealWidth: 345, maxWidth: 370)
                Timeline()
            }.dropArea(.viewport)
        }.padding(.horizontal, 26).schedulingSurface()
    }
    private var milestone: some View {
        let day = m.day
        return Button {
            m.sheet = .milestone(day)
        } label: {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    ForEach(day.types) { t in Tag(t.name, t.tint, icon: t.icon) }
                    Spacer()
                    Image(systemName: "pencil").foregroundStyle(Color.sub)
                }
                Text(day.milestone.title.nonempty ?? "Set today’s milestone").font(
                    .system(size: 19, weight: .semibold)
                ).tracking(-0.35)
                    .lineLimit(4).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if let title = m.info.direction.nonempty {
                    Label(title, systemImage: "flag").font(.system(size: 12)).foregroundStyle(Color.sub).lineLimit(
                        2
                    ).multilineTextAlignment(.leading)
                } else {
                    Note("One outcome to work toward today.")
                }
            }.surface().contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var conflicts: some View {
        ForEach(
            m.data.conflicts.values.filter { $0.local.day == m.selected || $0.external?.day == m.selected }.sorted
            { $0.id < $1.id }
        ) { item in
            VStack(alignment: .leading, spacing: 10) {
                Tag("Calendar conflict", .peach)
                Text(item.local.title).fontWeight(.semibold)
                Note("Your edit · " + item.local.placement.description)
                Note("Calendar · " + (item.external?.placement.description ?? "Removed"))
                HStack {
                    Tap("Keep draft") { m.resolve(item, keepMine: true) }
                    Tap("Use Calendar") { m.resolve(item, keepMine: false) }
                }
            }.surface()
        }
    }
    @ViewBuilder private var candidateList: some View {
        let tickets = m.data.tickets.values.filter {
            $0.milestoneDate == m.selected || m.day.picked.contains($0.id)
        }.sorted { $0.label < $1.label }
        if !tickets.isEmpty {
            Caption("Milestone tickets")
            VStack(spacing: 10) {
                ForEach(tickets) { ticket in
                    HStack(spacing: 9) {
                        Button {
                            m.toggle(ticket)
                        } label: {
                            Image(
                                systemName: m.day.picked.contains(ticket.id) ? "checkmark.circle.fill" : "circle"
                            )
                            .foregroundStyle(m.day.picked.contains(ticket.id) ? Color.sky : Color.muted)
                        }.help("Select for this date")
                        Button {
                            m.sheet = .issue(ticket)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ticket.title).lineLimit(2).multilineTextAlignment(.leading)
                                let blockers = m.data.blockers(ticket)
                                Note(
                                    ticket.label + " · "
                                        + (blockers.isEmpty
                                            ? ticket.status : "Blocked by " + blockers.joined(separator: ", ")))
                            }
                        }
                        Spacer()
                        Button {
                            m.sheet = .block(
                                Block(
                                    type: .execution, title: ticket.title,
                                    purpose: ticket.detail.nonempty ?? m.day.milestone.title,
                                    issueIDs: [ticket.id], placement: .anytime(m.selected)))
                        } label: {
                            Image(systemName: "plus").foregroundStyle(Color.sub)
                        }.help("Make a block")
                    }.buttonStyle(.plain)
                }
            }.surface()
        }
    }
}

struct BlockCard: View {
    @EnvironmentObject private var m: Planner
    let block: Block
    var body: some View {
        let selected = m.focusedID == block.id
        let b = block
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Image(systemName: b.type.icon).foregroundStyle(b.type.tint)
                Text(b.title).font(.system(size: 14, weight: .semibold)).lineLimit(2).strikethrough(b.isDone)
                Spacer()
                Menu {
                    Button("Edit block") { m.sheet = .block(b) }
                    if !b.isDone {
                        Button("Any time today") { m.place(b, .anytime(m.selected)) }
                        Button("Tomorrow") { m.place(b, .anytime(Day.plus(m.selected, 1))) }
                        ForEach(m.data.slots(m.selected, now: m.now, excluding: b.id), id: \.self) { hour in
                            Button(Day.time(hour)) { m.place(b, .timed(hour)) }
                        }
                    }
                    if m.data.blocks[b.id] == nil {
                        Button("Remove from draft") {
                            m.markEdit()
                            m.data.drafts[b.id] = nil
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            if let purpose = b.question?.nonempty ?? b.purpose.nonempty {
                Text(purpose).foregroundStyle(Color.sub).font(.system(size: 12)).lineLimit(2)
            }
            HStack {
                if b.isDone {
                    Tag("Done", .mintCue)
                } else {
                    Tag("\(b.minutes) min", .sub)
                    if m.data.drafts[b.id] != nil {
                        Tag(b.placement.kind == .suggested ? "Suggestion" : "Draft", .sky)
                    }
                    if b.placement.kind == .suggested {
                        Spacer()
                        Tap("Keep", "plus", .soft, size: 24) { m.place(b, .anytime(m.selected)) }
                    }
                }
            }
        }.surface(13).overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(selected ? Color.sky : .clear))
            .contentShape(Rectangle()).onTapGesture(count: 2) { m.sheet = .block(b) }
            .onTapGesture { m.focusedID = selected ? nil : b.id }
            .movable(b)
            .accessibilityAction(named: "Edit block") { m.sheet = .block(b) }
    }
}

struct Timeline: View {
    @EnvironmentObject private var m: Planner
    @State private var hovering: Int?
    private var display: [Block] {
        var list = m.work.filter { $0.placement.kind == .timed }
        if let plan = m.data.morning(m.selected) { list.insert(plan, at: 0) }
        return list
    }
    private var busy: [Busy] {
        let start = Day.date(m.selected)
        let end = Day.date(Day.plus(m.selected, 1))
        return m.data.busy.filter { ($0.placement.start ?? end) < end && ($0.placement.end ?? start) > start }
    }
    private let height: CGFloat = 62
    private var startHour: Int {
        let earliest = (display.map(\.start) + busy.compactMap(\.placement.start)).min()
        let first = earliest.map { Day.key($0) < m.selected ? 0 : Day.cal.component(.hour, from: $0) } ?? 9
        return min(9, m.data.preferences.startHour, first)
    }
    private var lastHour: Int {
        let latest = (display.map(\.end) + busy.compactMap(\.placement.end)).max()
        let end = latest.map { Day.key($0) > m.selected ? 24 : Day.cal.component(.hour, from: $0) + 1 } ?? 18
        return max(18, m.data.preferences.endHour, end)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Caption("Schedule")
                Tag("\(m.data.slots(m.selected,now:m.now).count)h open", .mintCue)
                Spacer()
                Tap("Suggest times", "wand.and.stars", .soft, size: 27) { m.offerTimes() }
            }
            ScrollView {
                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        ForEach(startHour..<lastHour, id: \.self) { h in
                            let time = Day.at(m.selected, h)
                            HStack(alignment: .top, spacing: 9) {
                                Text(time.formatted(.dateTime.hour())).font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color.sub).monospacedDigit().frame(
                                        width: 48, alignment: .trailing
                                    ).padding(.top, 6)
                                Button {
                                    m.add(.execution, placement: .timed(time))
                                } label: {
                                    VStack(spacing: 0) {
                                        Rule()
                                        Spacer()
                                        if hovering == h { Image(systemName: "plus").foregroundStyle(Color.sky) }
                                        Spacer()
                                    }.background(hovering == h ? Color.sky.opacity(0.07) : .clear)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).help("Add at \(Day.time(time))")
                            }.frame(height: height).contentShape(Rectangle())
                                .onHover { over in
                                    if over { hovering = h } else if hovering == h { hovering = nil }
                                }
                                .dropArea(.hour(time))
                        }
                    }
                    ForEach(busy) { event in
                        entry(event.placement) {
                            HStack {
                                Image(systemName: "lock.fill")
                                Text(event.title).lineLimit(1)
                                Spacer()
                                Text(event.placement.label).font(.system(size: 11)).lineLimit(1)
                            }.foregroundStyle(Color.sub).padding(.horizontal, 12)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    ForEach(display) { b in
                        entry(b.placement) { eventCard(b) }
                    }
                    if m.today == m.selected && y(m.now) >= 0 && y(m.now) < CGFloat(lastHour - startHour) * height
                    {
                        HStack(spacing: 0) {
                            Circle().frame(width: 6, height: 6)
                            Rectangle().frame(width: 7, height: 1)
                            Spacer(minLength: 0)
                            Rectangle().frame(width: 9, height: 1)
                        }
                        .foregroundStyle(Color.danger).padding(.leading, 53).offset(y: y(m.now) - 3)
                        .allowsHitTesting(false)
                    }
                }.padding(.trailing, 5)
            }
        }.padding(15).background(Color.tile.opacity(0.6), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Color.hairline)).padding(.bottom, 16)
    }
    private func y(_ date: Date) -> CGFloat {
        if Day.key(date) < m.selected { return 0 }
        if Day.key(date) > m.selected { return CGFloat(24 - startHour) * height }
        let time = Day.cal.dateComponents([.hour, .minute], from: date)
        return (CGFloat((time.hour ?? 0) - startHour) + CGFloat(time.minute ?? 0) / 60) * height
    }
    private func entry<V: View>(_ placement: Placement, @ViewBuilder content: () -> V) -> some View {
        let start = y(placement.start ?? m.now)
        let end = y(placement.end ?? m.now)
        return content().frame(maxWidth: .infinity).frame(height: max(20, end - start - 5))
            .padding(.leading, 57).offset(y: start + 3)
    }
    private func eventCard(_ b: Block) -> some View {
        let c = b.isDone ? Color.sub : b.type.tint
        let meeting = m.data.busy.contains { $0.placement.overlaps(b.placement) }
        return Button {
            if b.type == .planning {
                m.open(.plan(b.planningTarget ?? .init(kind: .day, targetDate: b.day)), from: b)
            } else {
                m.sheet = .block(b)
            }
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 3).padding(.vertical, 8)
                VStack(alignment: .leading, spacing: 4) {
                    Text(b.title).lineLimit(1).font(.system(size: 13, weight: .semibold)).strikethrough(b.isDone)
                    if (b.placement.interval?.duration ?? 0) > 2300 {
                        Text(b.placement.label).font(.system(size: 11)).foregroundStyle(c).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if meeting {
                    Tag("Conflict", .peach)
                } else if b.isDone {
                    Image(systemName: "checkmark.circle").foregroundStyle(c)
                } else if m.data.drafts[b.id] != nil {
                    Tag("Draft", c)
                } else if b.calendarEventId != nil {
                    Image(systemName: "calendar.badge.checkmark").foregroundStyle(c).help("Saved in Calendar")
                } else {
                    Image(systemName: b.type.icon).foregroundStyle(c)
                }
            }.padding(.horizontal, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(c.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                .background(Color.tile, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(c.opacity(0.24)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).movable(b)
            .contextMenu {
                if !b.isMorning && !b.isDone {
                    Button("Edit block") { m.sheet = .block(b) }
                    Button("Any time") { m.place(b, .anytime(b.day)) }
                    Button("Move to tomorrow") { m.place(b, .anytime(Day.plus(b.day, 1))) }
                    if m.data.blocks[b.id] != nil && b.type != .planning {
                        Button("Done") { m.open(.complete(b)) }
                    }
                }
            }
    }
}
