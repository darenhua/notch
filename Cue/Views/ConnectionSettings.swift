import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ConnectionSettings: View {
    @EnvironmentObject private var m: Planner
    @State private var disconnect: Integration?
    @State private var setup: Integration?
    @State private var clientDraft = ""
    @State private var importedSecret = ""
    @State private var linearKey = ""
    @State private var todoistKey = ""
    @State private var showKey = false
    private var prefs: Preferences { m.data.preferences }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            WorkspacePicker()
            ForEach(m.availability.keys.sorted(), id: \.self) { key in
                Text(m.availability[key] ?? "").foregroundStyle(Color.peach).textSelection(.enabled)
            }
            calendarCard
            projectCard
            AssistantSettings()
            Note(
                "Each workspace has a private database on this Mac. Sign-in tokens stay in Keychain or with your CLI. Only the active workspace syncs and shows reminders.",
                "lock")
        }
        .confirmationDialog(
            "Disconnect " + (disconnect?.name ?? "account") + "?",
            isPresented: Binding(
                get: { disconnect != nil }, set: { if !$0 { disconnect = nil } }), titleVisibility: .visible,
            presenting: disconnect
        ) { provider in
            Button("Disconnect", role: .destructive) { m.onDisconnect?(provider) }
        } message: { provider in
            Text(
                provider == .apple
                    ? "Cue will stop using Mac calendars in this workspace. Manage the system permission in Privacy & Security."
                    : "Cue will remove this workspace’s credential from Keychain. Linked work stays cached here. Pending writes wait for the same account."
            )
        }
    }
    private func header(_ title: String, provider: Integration, icon: String, ready: Bool, bound: Bool)
        -> some View
    {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(provider.calendar ? Color.sky : Color.mintCue)
            Text(title).font(.system(size: 16, weight: .semibold))
            if ready {
                Tag(provider.name, .mintCue, icon: "checkmark.circle.fill")
            } else if bound {
                Tag("Reconnect " + provider.name, .peach)
            } else {
                Tag("On this Mac", .sub)
            }
            Spacer()
            if ready {
                Tap("Refresh", "arrow.clockwise", .quiet, size: 28) { m.onSync?() }.disabled(m.refreshing)
            }
            if ready || bound {
                Tap(ready ? "Disconnect" : "Forget sign-in", nil, .quiet, size: 28) { disconnect = provider }
                    .disabled(m.refreshing || m.connecting != nil)
            }
        }
    }
    private var calendarCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            header(
                "Calendar", provider: prefs.calendarProvider, icon: "calendar", ready: m.calendarReady,
                bound: !prefs.calendarAccount.isEmpty)
            if let provider = m.connecting, provider.calendar {
                SignInProgress(provider: provider)
            } else if m.calendarReady {
                CalendarChoices()
            } else {
                Note(
                    "Schedule confirmed blocks in a dedicated calendar. Other calendars you select supply busy times only."
                )
                HStack(spacing: 10) {
                    if prefs.calendarAccount.isEmpty || prefs.calendarProvider == .google {
                        Tap("Connect Google Calendar", "arrow.up.right", .primary) { begin(.google) }
                        if !m.clientID(.google).isEmpty && setup != .google {
                            Tap("OAuth setup", nil, .quiet) { toggle(.google) }
                        }
                    }
                    if prefs.calendarAccount.isEmpty || prefs.calendarProvider == .apple {
                        Tap("Use Apple Calendar", "calendar.badge.plus") { m.onConnect?(.apple) }
                    }
                }.disabled(m.connecting != nil || m.localDemo)
                if setup == .google { googleSetup }
            }
        }.surface()
    }
    private var projectCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            header(
                "Project", provider: prefs.projectProvider, icon: "square.stack.3d.up", ready: m.projectReady,
                bound: !prefs.projectAccount.isEmpty)
            if let provider = m.connecting, !provider.calendar {
                SignInProgress(provider: provider)
            } else if m.projectReady {
                ProjectChoices()
            } else {
                Note(
                    "Choose a project for tasks. Linear also syncs milestones, blockers and reviewed research reports as project documents."
                )
                HStack(spacing: 10) {
                    if prefs.projectAccount.isEmpty || prefs.projectProvider == .linear {
                        Tap("Connect Linear", "arrow.up.right", .primary) { begin(.linear) }
                        if !m.clientID(.linear).isEmpty && setup != .linear {
                            Tap("OAuth setup", nil, .quiet) { toggle(.linear) }
                        }
                    }
                    if prefs.projectAccount.isEmpty || prefs.projectProvider == .todoist {
                        Tap("Use Todoist", "checkmark.circle") { toggle(.todoist) }
                    }
                }.disabled(m.connecting != nil || m.localDemo)
                if setup == .linear { linearSetup }
                if setup == .todoist { todoistSetup }
            }
        }.surface()
    }

    private func toggle(_ provider: Integration) {
        setup = setup == provider ? nil : provider
        clientDraft = setup == .google ? prefs.googleClientID : setup == .linear ? prefs.linearClientID : ""
        importedSecret = ""
        linearKey = ""
        todoistKey = ""
        showKey = false
    }
    private func selectedID(_ provider: Integration) -> String {
        if setup != provider { return m.clientID(provider) }
        return clientDraft.nonempty ?? (provider == .google ? m.registration.googleID : m.registration.linearID)
    }
    private func begin(_ provider: Integration) {
        let id = selectedID(provider)
        guard !id.isEmpty else {
            if setup != provider { toggle(provider) }
            return
        }
        do {
            try OAuthRegistration.validate(id, for: provider)
        } catch {
            if setup != provider { toggle(provider) }
            m.error = error.localizedDescription
            return
        }
        if provider == .google {
            if setup == .google { m.data.preferences.googleClientID = clientDraft.clean }
            m.onCredential?(.google, setup == .google ? importedSecret : "")
        } else {
            if setup == .linear { m.data.preferences.linearClientID = clientDraft.clean }
            m.onConnect?(provider)
        }
        clientDraft = ""
        importedSecret = ""
        linearKey = ""
        todoistKey = ""
        setup = nil
    }
    private var googleSetup: some View {
        VStack(alignment: .leading, spacing: 11) {
            Rule()
            Label("Set up Google sign-in", systemImage: "key").fontWeight(.semibold)
            Note(
                "Enable the Calendar API and create a Desktop app client in Google Cloud. Import the downloaded JSON or enter the client ID. Your browser will return to Cue automatically."
            )
            HStack {
                Tap("Import Desktop JSON", "square.and.arrow.down") { importGoogle() }
                Link(
                    "Google Cloud clients",
                    destination: URL(string: "https://console.cloud.google.com/auth/clients")!)
                Link(
                    "Calendar API",
                    destination: URL(
                        string: "https://console.cloud.google.com/apis/library/calendar-json.googleapis.com")!)
            }
            TextField(
                m.registration.googleID.nonempty ?? "Desktop client ID",
                text: Binding(
                    get: { clientDraft },
                    set: {
                        importedSecret = ""
                        clientDraft = $0
                    })
            ).cueInput()
            SecureField("Desktop client secret, if required", text: $importedSecret).cueInput()
            HStack {
                Tap("Continue with Google", "arrow.up.right", .primary) { begin(.google) }
                    .disabled(selectedID(.google).isEmpty || m.connecting != nil || m.localDemo)
                Tap("Cancel", nil, .quiet) { toggle(.google) }
            }
        }
    }
    private func importGoogle() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Use Desktop client"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let registration = try OAuthRegistration.desktop(file.read(upToCount: 65536) ?? Data())
            clientDraft = registration.googleID
            importedSecret = registration.googleSecret
        } catch { m.error = error.localizedDescription }
    }
    private var linearSetup: some View {
        VStack(alignment: .leading, spacing: 11) {
            Rule()
            Label("Set up Linear sign-in", systemImage: "key").fontWeight(.semibold)
            Note(
                "Create a Linear OAuth app with PKCE. Register this exact callback and paste the public client ID below."
            )
            HStack(spacing: 10) {
                Text(OAuthRegistration.linearRedirect).font(.system(size: 12, design: .monospaced)).textSelection(
                    .enabled)
                Tap("Copy", "doc.on.doc", .soft, size: 26) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(OAuthRegistration.linearRedirect, forType: .string)
                    m.notify("Callback copied.")
                }
                Link("Linear API settings", destination: URL(string: "https://linear.app/settings/api")!)
            }
            TextField(
                m.registration.linearID.nonempty ?? "Linear OAuth client ID",
                text: $clientDraft
            ).cueInput()
            HStack {
                Tap("Continue with Linear", "arrow.up.right", .primary) { begin(.linear) }
                    .disabled(selectedID(.linear).isEmpty || m.connecting != nil || m.localDemo)
                Tap("Cancel", nil, .quiet) { toggle(.linear) }
            }
            DisclosureGroup("Use a personal API key instead", isExpanded: $showKey) {
                HStack {
                    SecureField("Linear personal API key", text: $linearKey).cueInput()
                    Tap("Connect with key", "key") {
                        m.onCredential?(.linear, linearKey)
                        linearKey = ""
                        setup = nil
                    }
                    .disabled(linearKey.clean.isEmpty || m.connecting != nil || m.localDemo)
                }.padding(.top, 6)
            }
        }
    }
    private var todoistSetup: some View {
        VStack(alignment: .leading, spacing: 11) {
            Rule()
            Note(
                "Connect with a personal API token. Tasks and dates sync to Todoist. Blockers, milestones and research reports stay on this Mac."
            )
            SecureField("Todoist API token", text: $todoistKey).cueInput()
            HStack {
                Tap("Connect Todoist", "key", .primary) {
                    m.onCredential?(.todoist, todoistKey)
                    todoistKey = ""
                    setup = nil
                }
                .disabled(todoistKey.clean.isEmpty || m.connecting != nil || m.localDemo)
                Link(
                    "Find API token",
                    destination: URL(string: "https://app.todoist.com/app/settings/integrations/developer")!)
                Tap("Cancel", nil, .quiet) { toggle(.todoist) }
            }
        }
    }
}

private struct SignInProgress: View {
    @EnvironmentObject private var m: Planner
    @State private var redirect = ""
    let provider: Integration
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ProgressView().controlSize(.small)
                Text(
                    m.waitingForBrowser
                        ? "Finish signing in to " + provider.name + " in your browser."
                        : "Connecting " + provider.name + "…")
                Spacer()
                if m.waitingForBrowser {
                    Tap("Reopen browser", "arrow.up.right", .soft, size: 28) { m.onReopenBrowser?() }
                }
                Tap("Cancel", nil, .quiet, size: 28) { m.onCancelConnect?() }
            }
            if m.waitingForBrowser {
                DisclosureGroup("Browser couldn’t return to Cue?") {
                    VStack(alignment: .leading, spacing: 8) {
                        Note(
                            "If the final page at 127.0.0.1 won’t load, paste its full address here. Keep it private."
                        )
                        HStack {
                            SecureField("Full return URL", text: $redirect).cueInput()
                            Tap("Finish sign-in", "checkmark") {
                                defer { redirect = "" }
                                do { try m.onRedirect?(redirect) } catch { m.error = error.localizedDescription }
                            }.disabled(redirect.clean.isEmpty)
                        }
                    }.padding(.top, 8)
                }
            }
        }
    }
}

private struct WorkspacePicker: View {
    @EnvironmentObject private var m: Planner
    @State private var creating = false
    @State private var name = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Workspace").fontWeight(.medium)
                Picker("Workspace", selection: Binding(get: { m.profile }, set: { next in m.onWorkspace?(next) }))
                {
                    ForEach(m.profiles) { profile in Text(profile.name).tag(profile) }
                }.labelsHidden().frame(maxWidth: 225)
                Spacer()
                Tap("New workspace", "plus", .soft, size: 28) { creating.toggle() }
            }
            if creating {
                Note(
                    "Start with an empty local database and separate sign-ins. Your current plan stays here. Switch back anytime."
                )
                HStack {
                    TextField("Workspace name", text: $name).cueInput()
                    Tap("Create and open", "arrow.right", .primary) {
                        do { m.onWorkspace?(try WorkspaceProfile.create(name, among: m.profiles)) } catch {
                            m.error = error.localizedDescription
                        }
                    }.disabled(name.clean.isEmpty)
                    Tap("Cancel", nil, .quiet) { creating = false }
                }
            }
        }.disabled(m.refreshing || m.connecting != nil || m.generating || m.localDemo)
    }
}

private struct CalendarChoices: View {
    @EnvironmentObject private var m: Planner

    var body: some View {
        let p = m.data.preferences
        let names = m.calendars.filter { $0.key != p.calendar }.sorted {
            $0.value.localizedCaseInsensitiveCompare($1.value) == .orderedAscending
        }
        VStack(alignment: .leading, spacing: 12) {
            if let name = p.calendarName.nonempty {
                Label("Schedule  ·  " + name, systemImage: "checkmark.circle.fill").foregroundStyle(Color.mintCue)
            } else if p.calendarProvider == .apple {
                Note(
                    "Choose a writable account. Cue finds or creates a calendar named “" + m.profile.calendarName
                        + "” there.")
                ForEach(m.calendarSources.keys.sorted(), id: \.self) { id in
                    Tap("Use " + (m.calendarSources[id] ?? "account"), "calendar.badge.plus") {
                        m.onSystemDestination?(id)
                    }
                }
                if m.calendarSources.isEmpty && !m.refreshing {
                    Note("Add a writable account to macOS Calendar and refresh.")
                }
            } else {
                Tap("Create or find " + m.profile.calendarName + " calendar", "plus") { m.onCalendar?() }
            }
            if p.calendarProvider == .google {
                Text(p.calendarAccount).foregroundStyle(Color.sub).textSelection(.enabled)
            }
            if !names.isEmpty {
                DisclosureGroup(
                    "Check availability  ·  " + String(names.filter { p.calendars.contains($0.key) }.count)
                        + " selected"
                ) {
                    VStack(alignment: .leading, spacing: 9) {
                        Note("Only busy times are used. Cue never writes to these calendars.")
                        ForEach(names, id: \.key) { row in
                            Toggle(
                                row.value,
                                isOn: Binding(
                                    get: { m.data.preferences.calendars.contains(row.key) },
                                    set: { on in
                                        var ids = m.data.preferences.calendars.filter { $0 != row.key }
                                        if on { ids.append(row.key) }
                                        m.data.preferences.calendars = ids
                                        m.onSync?()
                                    }))
                        }
                    }.padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.disabled(m.refreshing || m.connecting != nil)
    }
}

private struct ProjectChoices: View {
    @EnvironmentObject private var m: Planner
    var body: some View {
        let p = m.data.preferences
        let projects = m.projects.sorted {
            $0.value.localizedCaseInsensitiveCompare($1.value) == .orderedAscending
        }
        VStack(alignment: .leading, spacing: 12) {
            Picker("Project", selection: Binding(get: { m.data.preferences.project }, set: { m.onProject?($0) })) {
                Text("Choose a project").tag("")
                if !p.project.isEmpty && m.projects[p.project] == nil {
                    Text(p.projectName.nonempty ?? "Saved project").tag(p.project)
                }
                ForEach(projects, id: \.key) { item in Text(item.value).tag(item.key) }
            }
            if !p.project.isEmpty {
                if p.projectProvider.requiresTeam {
                    Picker("Team", selection: $m.data.preferences.team) {
                        Text("Choose a team").tag("")
                        if !p.team.isEmpty && m.teams[p.team] == nil { Text("Saved team").tag(p.team) }
                        ForEach(m.teams.keys.sorted(), id: \.self) { id in Text(m.teams[id] ?? id).tag(id) }
                    }
                }
                if p.projectProvider.supportsDocuments {
                    Toggle(
                        "Save reviewed research reports to Linear Documents",
                        isOn: Binding(
                            get: { m.data.preferences.publishReports ?? false },
                            set: { m.data.preferences.publishReports = $0 }))
                    Note(
                        "Each completed research report can become a document in “" + p.projectLabel
                            + "”. Check the report before saving. The original notes file stays on this Mac.")
                } else {
                    Note(
                        p.projectProvider.name
                            + " receives tasks and dates. Milestones, blockers and research reports stay in this workspace."
                    )
                }
                Note("To switch projects after linking work, open a new workspace above.")
            } else if projects.isEmpty && !m.refreshing {
                Note("Create or join a project in " + p.projectProvider.name + ", then refresh.")
            }
        }.disabled(m.refreshing || m.connecting != nil)
    }
}
