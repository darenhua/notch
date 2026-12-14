import ServiceManagement
import SwiftUI

extension NSScreen {
    var cueID: String {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.stringValue ?? localizedName
    }
}
struct SettingsView: View {
    @EnvironmentObject private var m: Planner
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Picker("Section", selection: $m.settingsTab) {
                Text("Reminders").tag(0)
                Text("Connections").tag(1)
                Text("Planning").tag(2)
                Text("Data & help").tag(3)
            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 560)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch m.settingsTab {
                    case 0: reminders
                    case 1: ConnectionSettings()
                    case 2: planning
                    default: about
                    }
                }.padding(.trailing, 4).padding(.bottom, 24)
            }
        }.padding(.horizontal, 26)
            .onAppear { if !m.availability.isEmpty { m.settingsTab = 1 } }
    }

    private var reminders: some View {
        Group {
            Caption("Availability")
            VStack(alignment: .leading, spacing: 15) {
                Toggle("Open at login", isOn: Binding(get: { m.login }, set: { m.onLogin?($0) }))
                if !m.loginNote.isEmpty {
                    Note(m.loginNote)
                    Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                }
                Rule()
                Toggle("Pause the notch and reminders", isOn: $m.data.preferences.paused)
                Toggle("Notify at start and deadline", isOn: $m.data.preferences.notifications)
                Note("Alerts are optional. The edge stays silent by default.")
            }.toggleStyle(.switch).surface()
            Caption("Screen")
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Picker(
                        "Display",
                        selection: Binding(
                            get: { m.data.preferences.screenID ?? "" },
                            set: { m.data.preferences.screenID = $0.nonempty })
                    ) {
                        Text("Main display").tag("")
                        ForEach(NSScreen.screens, id: \.cueID) { display in
                            Text(display.localizedName).tag(display.cueID)
                        }
                    }.frame(maxWidth: 370)
                    Spacer()
                    Tap("Show notch", "menubar.rectangle") { m.onReveal?() }.disabled(m.data.preferences.paused)
                }
                Toggle("Keep Cue below the menu bar", isOn: $m.data.preferences.inset)
                Toggle("Reduce motion", isOn: $m.data.preferences.reduceMotion)
                HStack {
                    Text("Edge brightness")
                    Slider(value: $m.data.preferences.strength, in: 0...1.5, step: 0.05).frame(maxWidth: 320)
                    Text("\(Int((m.data.preferences.strength*100).rounded()))%").monospacedDigit().foregroundStyle(
                        Color.sub)
                }
                HStack(spacing: 12) {
                    Tag("Start", .sky)
                    Tag("Halfway", .yellow)
                    Tag("80%", .peach)
                    Tag("Overdue", .danger)
                    Spacer()
                    Tap(m.previewing ? "Stop preview" : "Preview edge", m.previewing ? "stop.fill" : "play.fill") {
                        m.onPreview?()
                    }.disabled(m.data.preferences.paused || m.data.preferences.strength == 0)
                }
                Note("The solid edge and wisps pull back around your pointer. Clicks pass through to the Mac.")
            }.surface()
        }
    }
    private var planning: some View {
        Group {
            Caption("Plan my day  ·  9:00–10:00")
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    ForEach(0..<7, id: \.self) { n in
                        let active = m.data.preferences.planningDays.contains(n)
                        Tap(
                            Day.date(Day.plus(m.week, n)).formatted(.dateTime.weekday(.abbreviated)), nil,
                            active ? .primary : .soft
                        ) {
                            if active {
                                m.data.preferences.planningDays.removeAll { $0 == n }
                            } else {
                                m.data.preferences.planningDays.append(n)
                            }
                        }
                    }
                }
                Note("Choose the days when your morning planning reminder should appear.")
                Rule()
                HStack {
                    Text("Suggest hours from")
                    Picker("", selection: $m.data.preferences.startHour) {
                        ForEach(0..<m.data.preferences.endHour, id: \.self) { h in
                            Text(Day.time(Day.at(m.today, h))).tag(h)
                        }
                    }.labelsHidden().frame(width: 120)
                    Text("to")
                    Picker("", selection: $m.data.preferences.endHour) {
                        ForEach((m.data.preferences.startHour + 1)...24, id: \.self) { h in
                            Text(Day.time(Day.at(m.today, h))).tag(h)
                        }
                    }.labelsHidden().frame(width: 120)
                    Spacer()
                }
            }.surface()
            AssistantSettings()

        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                CueMark().frame(width: 32)
                Text("Cue").font(.system(size: 22, weight: .semibold))
                Tag(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1")
            }
            Note(
                "Plans, notes, drafts, history and sync metadata live in Application Support on this Mac. Exports may contain private information."
            )
            HStack {
                Tap("Export records", "square.and.arrow.up") { m.onExport?(nil) }
                Tap("How to use Cue", "questionmark.circle") { m.sheet = .help }
                Tap("Quit Cue", "power", .quiet) { NSApp.terminate(nil) }
            }
            Rule()
            Note(
                "Closing the planner leaves reminders on. To remove Cue, disable Open at login, disconnect both accounts and quit. Move Cue.app to Trash. Your local records remain until you remove them."
            )
            HStack {
                Tap("Show data folder", "folder") { m.onFolder?() }
                Tap("Archive and start fresh", "archivebox", .quiet) { m.onArchive?() }.disabled(m.localDemo)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).surface()
    }
}

struct SyncView: View {
    @EnvironmentObject private var m: Planner
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack {
                    if m.refreshing { ProgressView().controlSize(.small) }
                    Text(m.unresolved.isEmpty ? "No pending changes" : "\(m.unresolved.count) pending changes")
                        .font(.system(size: 19, weight: .semibold))
                    Spacer()
                    if !m.unresolved.isEmpty { Tap("Retry failed", "arrow.clockwise") { m.onRetry?(nil) } }
                }
                HStack {
                    Note(
                        "Calendar  ·  " + (m.data.calendarSync?.formatted() ?? "Local only")
                            + (m.data.preferences.calendar.isEmpty || m.calendarReady
                                ? "" : " · Cached"))
                    Spacer()
                    Note(
                        (m.data.preferences.projectBound ? m.data.preferences.projectProvider.name : "Project")
                            + "  ·  " + (m.data.projectSync?.formatted() ?? "Local only")
                            + (m.data.preferences.project.isEmpty || m.projectReady
                                ? "" : " · Cached"))
                }
                if !m.data.conflicts.isEmpty {
                    ForEach(m.data.conflicts.values.sorted { $0.id < $1.id }) { c in
                        HStack {
                            Text("Resolve “\(c.local.title)”")
                            Spacer()
                            Tap("Open day") { m.go(.day, date: c.local.day) }
                        }
                    }
                }
                if m.data.journal.isEmpty {
                    Empty(
                        "arrow.triangle.2.circlepath", "Your records are on this Mac",
                        "Connect a calendar or project in Settings to see verified changes here.")
                }
                ForEach((m.unresolved + m.data.journal.filter { $0.status == .verified }.reversed()).prefix(120)) {
                    item in
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.title).fontWeight(.semibold)
                            Note(
                                item.provider.name + " · "
                                    + item.kind.rawValue.capitalized)
                            if let error = item.error {
                                Text(error).foregroundStyle(Color.peach).font(.system(size: 12)).textSelection(
                                    .enabled)
                            }
                            if let version = item.remoteVersion { Note("Version · " + version).lineLimit(1) }
                            if let id = item.remoteID {
                                Text(id).font(.system(size: 10, design: .monospaced)).foregroundStyle(Color.muted)
                                    .textSelection(.enabled)
                            }
                        }
                        Spacer()
                        Tag(item.status.rawValue.capitalized, item.status == .verified ? .mintCue : .peach)
                        if item.kind == .document, item.status == .verified, let link = item.remoteURL?.webURL {
                            Link("Open document", destination: link).foregroundStyle(Color.sky)
                        }
                        if item.status == .failed {
                            Tap("Retry") { m.onRetry?(item.id) }
                        } else if item.status == .conflict && item.block == nil {
                            if let fresh = m.latestVersion(of: item) {
                                Tap("Review") { m.sheet = .changed(item, fresh) }
                            } else {
                                Tap("Refresh") { m.onSync?() }.disabled(m.refreshing)
                            }
                        }
                    }.surface()
                }
            }.padding(.horizontal, 26).padding(.bottom, 22)
        }
    }
}
