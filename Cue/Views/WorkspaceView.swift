import SwiftUI

struct WorkspaceView: View {
    @ObservedObject var model: Planner
    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 178).background(Color.rail)
            Rectangle().fill(Color.hairline).frame(width: 1)
            VStack(spacing: 0) {
                header
                if let problem = model.savingProblem {
                    Text(problem).foregroundStyle(Color.danger).padding(.horizontal, 24)
                }
                if !model.availability.isEmpty && model.page != .settings {
                    HStack {
                        Image(systemName: "exclamationmark.triangle")
                        Text(
                            model.availability.sorted(by: { $0.key < $1.key }).map { $0.value }.joined(
                                separator: "  ·  ")
                        ).lineLimit(2)
                        Spacer()
                        Button("Details") { model.go(.settings) }.buttonStyle(.plain)
                    }.font(.system(size: 12)).foregroundStyle(Color.peach).padding(10)
                        .background(Color.peach.opacity(0.08))
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if model.page == .day || model.page == .week { footer }
            }
            .overlay(alignment: .bottom) {
                if let text = model.message {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle").foregroundStyle(Color.sky)
                        Text(text).lineLimit(3)
                        Button {
                            model.message = nil
                        } label: {
                            Image(systemName: "xmark")
                        }.buttonStyle(.plain)
                    }.font(.system(size: 12, weight: .medium)).surface(11, color: Color(hex: 0x313640), radius: 10)
                        .shadow(color: .black.opacity(0.25), radius: 12).padding(
                            .bottom, model.page == .day || model.page == .week ? 78 : 15)
                }
            }
        }.background(Color.bg).foregroundStyle(Color.ink).tint(Color.sky)
            .frame(minWidth: 960, minHeight: 660)
            .sheet(item: $model.sheet) { sheet in
                SheetView(model: model, sheet: sheet)
                    .preferredColorScheme(.dark).environmentObject(model).tint(.sky)
            }
            .alert(
                "Cue",
                isPresented: Binding(
                    get: { model.error != nil && model.sheet == nil }, set: { if !$0 { model.error = nil } })
            ) {
                Button("OK") { model.error = nil }
            } message: {
                Text(model.error ?? "")
            }
            .preferredColorScheme(.dark)
            .environmentObject(model)
    }
    @ViewBuilder private var content: some View {
        switch model.page {
        case .projects: ProjectsView()
        case .day: DayView()
        case .week: WeekView()
        case .reflect: ReflectView()
        case .history: HistoryView()
        case .settings: SettingsView()
        case .sync: SyncView()
        }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                CueMark().frame(width: 28, height: 28)
                Text("Cue").font(.system(size: 22, weight: .semibold)).tracking(-0.7)
            }.padding(.leading, 8).padding(.top, 16).padding(.bottom, 24)
            ForEach([Page.projects, .day, .week, .reflect, .history], id: \.self) { destination in
                nav(destination)
            }
            if model.page == .projects {
                ScrollView { ProjectPicker() }
                    .frame(maxHeight: 310)
            } else {
                Tap("New block", "plus", .quiet) { model.add(.research) }.keyboardShortcut("n")
                    .padding(.top, 8)
            }
            Spacer()
            if model.localDemo { Tag("Preview data", .peach).padding(.leading, 10) }
            if model.data.preferences.paused {
                Button {
                    model.data.preferences.paused = false
                } label: {
                    Tag("Resume reminders", .peach, icon: "play.fill")
                }.buttonStyle(.plain)
            } else if model.page != .projects {
                let m = Moment.resolve(model.data, at: model.now)
                Button {
                    model.open(.show(m.block))
                } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Circle().fill(m.glowing ? Color(rgb: Hue.elapsed(m.fraction).accent) : Color.sub)
                                .frame(width: 6, height: 6)
                            Caption(m.glowing ? "In progress" : m.mode == .between ? "Up next" : "Tomorrow")
                        }
                        Text(m.block.title).font(.system(size: 13, weight: .medium)).lineLimit(2)
                        Text(m.status).font(.system(size: 11)).foregroundStyle(Color.sub).lineLimit(2)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Rule().padding(.vertical, 8)
            nav(.sync)
            nav(.settings)
        }.padding(12)
    }
    private func nav(_ page: Page) -> some View {
        let active = page == model.page
        return Button {
            model.go(page)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: page.icon).frame(width: 18).foregroundStyle(active ? Color.sky : Color.sub)
                Text(page.rawValue)
                Spacer()
                if page == .sync && model.unresolved.count > 0 { Tag("\(model.unresolved.count)", .peach) }
            }.font(.system(size: 14, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Color.ink : Color(hex: 0xC6C9D1)).padding(.horizontal, 10).frame(
                    height: 36
                )
                .background(active ? Color.white.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var header: some View {
        HStack(spacing: 10) {
            if model.page == .day || model.page == .week {
                let day = model.page == .day
                let step = day ? 1 : 7
                let title =
                    day
                    ? Day.date(model.selected).formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
                    : Day.date(model.week).formatted(.dateTime.month(.abbreviated).day()) + " – "
                        + Day.date(Day.plus(model.week, 6)).formatted(.dateTime.month(.abbreviated).day())
                Text(title).font(.system(size: 25, weight: .semibold)).tracking(-0.65)
                HStack(spacing: 1) {
                    Tap("", "chevron.left", .quiet, size: 27) { move(-step) }.help("Previous")
                    Tap("", "chevron.right", .quiet, size: 27) { move(step) }.help("Next")
                }
                Tap(day ? "Today" : "This week", nil, .soft, size: 27) { model.go(model.page, date: model.today) }
                Spacer()
                Menu {
                    ForEach(WorkType.allCases) { t in
                        Button(t.name, systemImage: t.icon) { model.add(t) }
                    }
                } label: {
                    Label("Add block", systemImage: "plus")
                }.fixedSize()
                if day {
                    Tap("Prepare day", "sparkles") {
                        model.preparePlan()
                    }.disabled(model.generating)
                } else {
                    Tap("Plan week", "sparkles") { model.preparePlan() }.disabled(model.generating)
                }
            } else {
                Text(model.page.rawValue).font(.system(size: 25, weight: .semibold)).tracking(-0.65)
                Spacer()
                if model.page == .projects {
                    Tap(
                        model.sampleProject ? "My projects" : "Explore example",
                        model.sampleProject ? "arrow.left" : "play.circle", .quiet
                    ) { model.sampleProject.toggle() }
                    if !model.sampleProject {
                        Tap("New project", "plus", .soft) { model.newProject() }
                            .disabled(model.portfolio.active.count >= Portfolio.limit).keyboardShortcut("n")
                    }
                }
                if model.page == .reflect { Tap("New research", "plus") { model.add(.research) } }
                if model.page == .sync {
                    Tap("Refresh", "arrow.clockwise") { model.onSync?() }.disabled(model.refreshing)
                }
            }
        }.padding(.horizontal, 26).frame(height: 74)
    }
    private func move(_ delta: Int) { model.go(model.page, date: Day.plus(model.selected, delta)) }
    private var footer: some View {
        VStack(spacing: 0) {
            Rule()
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(Color.sky)
                TextField(
                    model.data.preferences.assistant
                        ? "Ask for a change…" : "Try “split”, “any time” or “tomorrow”…", text: $model.instructions
                )
                .textFieldStyle(.plain).font(.system(size: 14)).onSubmit { model.adjust() }
                if model.generating {
                    ProgressView().controlSize(.small)
                } else {
                    Tap("Adjust", nil, .soft, size: 29) { model.adjust() }.disabled(
                        model.instructions.clean.isEmpty)
                }
                Rectangle().fill(Color.hairline).frame(width: 1, height: 23)
                Tap("", "arrow.uturn.backward", .quiet) { model.undoLast() }.disabled(model.undo.isEmpty).help(
                    "Undo draft edit")
                Tap("Discard", nil, .quiet) { model.discard() }.disabled(
                    model.review.count == 0 && model.work.filter { $0.placement.kind == .suggested }.isEmpty)
                let count = model.review.count
                Tap(
                    count > 0 ? "Review \(count) change\(count == 1 ? "" : "s")" : "Keep this plan", "checkmark",
                    .primary, size: 35
                ) {
                    model.sheet = .review(model.review)
                }.disabled(model.generating || model.savingProblem != nil).keyboardShortcut(
                    .return, modifiers: .command)
            }.padding(.horizontal, 24).frame(height: 68)
        }.background(Color.rail)
    }
}
