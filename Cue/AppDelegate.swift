import AppKit
import CoreServices
import OSLog
import PostHog
import ServiceManagement
import SwiftUI
import UserNotifications

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var model: Planner!
    var storage: (any WorkspaceRepository)?
    private var profile = WorkspaceProfile.active
    var openRepository: (WorkspaceProfile) throws -> any WorkspaceRepository = { try Storage(at: $0.location) }
    var makeAdapters: (RemoteClient, WorkspaceProfile) -> Adapters = { Adapters.standard($0, profile: $1) }
    var sync: SyncEngine?
    var diskError: String?
    var window: NSWindow!
    var status: NSStatusItem!
    var dropdown: Dropdown?
    var aura: Aura?
    var sleeping = false
    var timer: Timer?
    var observers = [NSObjectProtocol]()
    private var lastMinute = -1
    private var lastPrefs: Preferences?
    private var refreshing = false
    private var debugMode = false
    private var activeMoment: Moment?
    private var glowPreview: Date?
    private var lastNotices: [String] = []
    private var nextBoundary: Date = .distantFuture

    // The project token is a public client-side key that ships in the binary. Scheme
    // environment variables (POSTHOG_PROJECT_TOKEN, POSTHOG_HOST) only override it locally.
    private static let posthogProjectToken = "phc_BEVsKRJx3bGoGQLoWWnmmRyo5zAtnYiTL6KMbRW9VUUJ"
    private static let posthogHost = "https://us.i.posthog.com"

    private func configurePostHog() {
        let env = ProcessInfo.processInfo.environment
        func value(_ key: String, _ fallback: String) -> String {
            let v = env[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return v.isEmpty ? fallback : v
        }
        let token = value("POSTHOG_PROJECT_TOKEN", Self.posthogProjectToken)
        guard !token.isEmpty else {
            #if DEBUG
                Logger(subsystem: Bundle.main.bundleIdentifier ?? "Cue", category: "PostHog")
                    .error("POSTHOG_PROJECT_TOKEN variable required by PostHog is missing or un-configured, this causes events to be silently missed. This error stops appearing once POSTHOG_PROJECT_TOKEN is configured")
            #endif
            return
        }
        let config = PostHogConfig(projectToken: token, host: value("POSTHOG_HOST", Self.posthogHost))
        config.captureApplicationLifecycleEvents = true
        config.errorTrackingConfig.autoCapture = true
        // Logs: only lines Cue emits through PostHogSDK.shared.logger are exported.
        config.logs.serviceName = "cue"
        #if DEBUG
            config.debug = true
            config.logs.environment = "development"
        #else
            config.logs.environment = "production"
        #endif
        PostHogSDK.shared.setup(config)
        PostHogSDK.shared.logger?.info("app launched")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        var w = Workspace()
        var now = Date()
        #if DEBUG
            let args = CommandLine.arguments
            if args.contains("--check") {
                Task { @MainActor in
                    do {
                        try await Checks.run()
                        exit(0)
                    } catch {
                        print(error.localizedDescription)
                        exit(1)
                    }
                }
                return
            }
            if args.contains("--fixture") {
                debugMode = true
                (w, now) = Fixtures.example(
                    type: args.compactMap(WorkType.init(rawValue:)).first ?? .research,
                    elapsed: args.compactMap(Int.init).first ?? 78)
            }
        #endif
        if !debugMode {
            let others = NSRunningApplication.runningApplications(
                withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            if let existing = others.first(where: {
                $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
            }) {
                existing.activate()
                DistributedNotificationCenter.default().postNotificationName(
                    .init("app.cueplan.show"), object: nil, userInfo: nil, deliverImmediately: true)
                NSApp.terminate(nil)
                return
            }
            configurePostHog()
        }
        if !debugMode {
            do {
                let db = try openRepository(profile)
                w = try db.load()
                try db.save(w)
                storage = db
            } catch {
                NSApp.activate(ignoringOtherApps: true)
                NSAlert(error: error).runModal()
                NSApp.terminate(nil)
                return
            }
        }
        model = Planner(data: w, now: now)
        if debugMode {
            let fixed = now
            model.nowSource = { fixed }
            model.localDemo = true
        }
        configure()
        configureMenu()
        sync?.start()
        buildWindow()
        observeSystem()
        refresh(force: true)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let atLogin =
            NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(
                forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
        if (!w.acknowledged || !atLogin || debugMode)
            && !(debugMode && CommandLine.arguments.contains("--lifecycle"))
        {
            show()
            if !w.acknowledged { model.sheet = .welcome }
        }
        #if DEBUG
            if debugMode { demo() }
        #endif
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if let host = model?.signingInHost {
            model.signingInHost = nil
            model.checkAssistant(host)
        }
    }

    private func configure() {
        let m = model!
        m.window = { [weak self] in self?.show() }
        m.onReveal = { [weak self] in self?.dropdown?.reveal() }
        m.onPreview = { [weak self] in
            guard let self else { return }
            self.glowPreview = self.glowPreview == nil ? Date() : nil
            self.model.previewing = self.glowPreview != nil
            self.refresh(force: true)
        }
        m.onLogin = { [weak self] val in self?.login(val) }
        m.onConfirm = { [weak self] in
            self?.refresh(force: true)
            self?.sync?.request(refresh: true)
        }
        if !debugMode {
            m.profile = profile
            m.profiles = WorkspaceProfile.all
            m.onWorkspace = { [weak self] profile in self?.switchWorkspace(profile) }
            let client = RemoteClient(vault: Vault(namespace: profile.namespace))
            let engine = SyncEngine(m, client: client, adapters: makeAdapters(client, profile))
            engine.canWrite = { [weak self] in self?.diskError == nil }
            sync = engine
        }
        m.onSave = { [weak self, weak m] w in
            guard let self, self.model === m else { return }
            do {
                try self.storage?.save(w)
                if self.diskError != nil { DispatchQueue.main.async { [weak m] in m?.savingProblem = nil } }
                self.diskError = nil
            } catch {
                let first = self.diskError == nil
                self.diskError = error.localizedDescription
                if first {
                    DispatchQueue.main.async { [weak m] in
                        m?.savingProblem = error.localizedDescription
                        m?.error = error.localizedDescription
                    }
                }
            }
            self.scheduleRefresh()
        }
        if let db = storage {
            m.onCommit = { try db.commit($0) }
            m.onFolder = { NSWorkspace.shared.open(db.root) }
            m.onArchive = { [weak self] in self?.archive() }
            m.onExport = { [weak m] edition in
                guard let m else { return }
                do { try db.export(edition, workspace: m.data) } catch { m.error = error.localizedDescription }
            }
        }
        m.prepare = { [weak m] op in m?.askAssistant(op) }
        refreshLogin()
    }

    // Switch only at a stable boundary. A new database must open and validate
    // before the current planner or its connections are released.
    private func switchWorkspace(_ next: WorkspaceProfile) {
        guard !debugMode, profile != next else { return }
        guard !model.generating, sync?.isBusy != true, model.savingProblem == nil, model.checkingHosts.isEmpty,
            model.sheet == nil
        else {
            model.notify("Finish the current save or connection before switching.")
            return
        }
        do {
            try storage?.save(model.data)
            let db = try openRepository(next)
            var state = try db.load()
            state.acknowledged = true
            try db.save(state)
            try next.activate()
            model.onSave = nil
            model.onCommit = nil
            model.onExport = nil
            model.onFolder = nil
            model.onWorkspace = nil
            dropdown?.stop()
            dropdown = nil
            aura?.hide()
            aura = nil
            lastPrefs = nil
            lastNotices = []
            activeMoment = nil
            lastMinute = -1
            glowPreview = nil
            diskError = nil
            sync = nil
            profile = next
            storage = db
            model = Planner(data: state, now: Date())
            model.page = .settings
            model.settingsTab = 1
            configure()
            sync?.start()
            let frame = window.frame
            window.contentViewController = NSHostingController(rootView: WorkspaceView(model: model))
            window.setFrame(frame, display: true)
            refresh(force: true)
            model.notify("Opened " + profile.name + ".")
        } catch { model.error = error.localizedDescription }
    }

    func scheduleRefresh() {
        guard !refreshing else { return }
        refreshing = true
        DispatchQueue.main.async { [weak self] in
            self?.refreshing = false
            self?.refresh(force: true)
        }
    }
    private func archive() {
        guard !model.refreshing, !model.generating, sync?.isBusy != true, model.accountsReady.isEmpty,
            let store = storage
        else {
            model.error = "Finish syncing and disconnect both providers first."
            return
        }
        let alert = NSAlert()
        alert.messageText = "Archive this workspace and start fresh?"
        alert.informativeText =
            "Cue will keep your plans, editions and pending changes in a dated archive, then quit. Pending writes will stop. The next launch starts an empty workspace. Remote records remain unchanged."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Archive and quit")
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            try store.save(model.data)
            let url = try store.archive()
            model.onSave = nil
            NSWorkspace.shared.activateFileViewerSelecting([url])
            NSApp.terminate(nil)
        } catch { model.error = error.localizedDescription }
    }
    private func login(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            refreshLogin()
        } catch {
            model.error = error.localizedDescription
            refreshLogin()
        }
    }
    func refreshLogin() {
        let status = SMAppService.mainApp.status
        model.login = status == .enabled
        model.loginNote = status == .requiresApproval ? "Allow Cue under Login Items to start automatically." : ""
    }
    private func observeSystem() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
        ] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.sleeping = true
                        self?.refresh(force: true)
                    }
                })
        }
        for name in [
            NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.sleeping = false
                        self?.refresh(force: true)
                        self?.model.onSync?()
                    }
                })
        }
        for name in [
            NSApplication.didChangeScreenParametersNotification, .NSSystemClockDidChange,
            .NSSystemTimeZoneDidChange, .NSCalendarDayChanged,
        ] {
            observers.append(
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh(force: true) }
                })
        }
        observers.append(
            DistributedNotificationCenter.default().addObserver(
                forName: .init("app.cueplan.show"), object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.show() }
            })
    }
    func refresh(force: Bool = false) {
        if !sleeping { sync?.tick() }
        let m = model!
        let p = m.data.preferences
        guard let screen = NSScreen.screens.first(where: { $0.cueID == p.screenID }) ?? NSScreen.screens.first
        else { return }
        let now = m.nowSource()
        let minute = Int(now.timeIntervalSince1970 / 60)
        let fraction =
            activeMoment.map {
                now.timeIntervalSince($0.block.start) / max(1, $0.block.end.timeIntervalSince($0.block.start))
            } ?? 0
        let nextStep =
            activeMoment?.glowing == true && ((0.44...0.51).contains(fraction) || (0.77...0.81).contains(fraction))
        guard force || lastMinute != minute || nextStep || now >= nextBoundary || glowPreview != nil else {
            return
        }
        if lastMinute != minute || force {
            if Day.key(now) != m.today && m.selected == m.today { m.selected = Day.key(now) }
            m.now = now
        }
        lastMinute = minute
        let moment = Moment.resolve(m.data, at: now)
        activeMoment = moment
        let changes = [moment.block.start, moment.block.end] + moment.next.map(\.start)
        nextBoundary = changes.filter { $0 > now }.min() ?? .distantFuture
        if dropdown == nil {
            dropdown = Dropdown(screen: screen, moment: moment, data: m.data) { [weak self] action in
                guard let self else { return }
                self.dropdown?.dismiss()
                self.model.open(action, from: self.activeMoment?.block)
            }
            dropdown?.onExpand = { [weak self] in self?.sync?.expanded() }
            do { aura = try Aura(frame: screen.frame) } catch {
                m.availability["Metal"] = "The edge couldn’t start. " + error.localizedDescription
            }
        }
        dropdown?.update(screen: screen, moment: moment, data: m.data, sleeping: sleeping)
        var light = moment
        if let preview = glowPreview {
            let elapsed = Date().timeIntervalSince(preview)
            if elapsed >= 12 || sleeping || p.paused {
                glowPreview = nil
                m.previewing = false
            } else {
                let simulated = now.addingTimeInterval(-elapsed * 360)
                let block = Block(type: .execution, title: "Preview", purpose: "", placement: .timed(simulated))
                light = Moment(mode: .active, block: block, next: [], now: now)
            }
        }
        aura?.update(light, screen: screen, prefs: p, sleeping: sleeping)
        status.button?.toolTip = p.paused ? "Cue is paused" : moment.block.title + " · " + moment.status
        if lastPrefs?.notifications != p.notifications && !debugMode && p.notifications {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { granted, error in
                Task { @MainActor in
                    if !granted {
                        m.data.preferences.notifications = false
                        m.error =
                            error?.localizedDescription ?? "Allow notifications in System Settings to use alerts."
                    } else {
                        self.lastNotices = []
                        self.updateNotifications()
                    }
                }
            }
        }
        if !debugMode && (force || lastPrefs != p) && (p.notifications || lastPrefs?.notifications != false) {
            updateNotifications()
        }
        lastPrefs = p
    }
    private func updateNotifications() {
        let p = model.data.preferences
        let center = UNUserNotificationCenter.current()
        guard p.notifications && !p.paused && !sleeping else {
            if !sleeping && (lastPrefs == nil || !lastNotices.isEmpty) {
                center.removeAllPendingNotificationRequests()
                lastNotices = []
            }
            return
        }
        var list = model.data.blocks.values.filter { !$0.isDone && $0.placement.kind == .timed }
        for i in 0...7 {
            if let m = model.data.morning(Day.plus(model.today, i)) { list.append(m) }
        }
        let pending = Array(list.filter({ $0.end > model.now }).sorted(by: Workspace.byTime).prefix(30))
        let keys = pending.map { $0.id + "@" + Wire.stamp($0.start) + "/" + Wire.stamp($0.end) }
        if keys == lastNotices && lastPrefs != nil { return }
        lastNotices = keys
        center.removeAllPendingNotificationRequests()
        for b in pending {
            for (suffix, time) in [("start", b.start), ("end", b.end)] where time > model.now {
                let content = UNMutableNotificationContent()
                content.title = "Cue"
                content.body =
                    suffix == "start" ? "Your next block is starting." : "Your block has reached its deadline."
                let comps = Day.cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: time)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(
                    UNNotificationRequest(identifier: b.id + "-" + suffix, content: content, trigger: trigger))
            }
        }
    }

    private func buildWindow() {
        let view = NSHostingController(rootView: WorkspaceView(model: model))
        let w = NSWindow(contentViewController: view)
        w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        w.title = "Cue"
        w.appearance = NSAppearance(named: .darkAqua)
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.backgroundColor = NSColor(Color.bg)
        w.isReleasedWhenClosed = false
        w.isMovableByWindowBackground = true
        w.minSize = NSSize(width: 960, height: 690)
        let f = NSScreen.main?.visibleFrame ?? .init(x: 0, y: 0, width: 1300, height: 850)
        w.setContentSize(.init(width: min(1150, f.width - 40), height: min(815, f.height - 50)))
        w.center()
        if !debugMode { w.setFrameAutosaveName("CueWorkspace") }
        window = w
    }
    @objc func show() {
        guard window != nil else { return }
        refreshLogin()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func configureMenu() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon =
            NSImage(systemSymbolName: "circle.dashed.inset.filled", accessibilityDescription: "Cue")
            ?? NSImage(systemSymbolName: "circle.circle", accessibilityDescription: "Cue")
        icon?.isTemplate = true
        status.button?.image = icon
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        let bar = NSMenu()
        let appMenu = NSMenu()
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
        appMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit Cue", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (name, key, selector) in [
            ("Undo", "z", "undo:"), ("Redo", "Z", "redo:"), ("Cut", "x", "cut:"), ("Copy", "c", "copy:"),
            ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:"),
        ] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
    }
    @objc func settings() {
        model.go(.settings)
        show()
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let moment = Moment.resolve(model.data, at: model.nowSource())
        let names = [
            moment.block.title, "Open Cue", "Plan my day", "Plan the week", "Add research…", "History",
            "Settings…", model.data.preferences.paused ? "Resume reminders" : "Pause reminders", "Quit Cue",
        ]
        for (index, name) in names.enumerated() {
            if [1, 6, 8].contains(index) { menu.addItem(.separator()) }
            let item = menu.addItem(
                withTitle: String(name.prefix(65)), action: #selector(selected(_:)),
                keyEquivalent: index == 8 ? "q" : "")
            item.tag = index
            item.target = self
        }
    }
    @objc private func selected(_ item: NSMenuItem) {
        let m = model!
        switch item.tag {
        case 0: dropdown?.reveal()
        case 1: show()
        case 2: m.open(.plan(.init(kind: .day, targetDate: m.today)))
        case 3: m.open(.plan(.init(kind: .week, targetDate: m.today)))
        case 4: m.open(.capture)
        case 5:
            m.go(.history)
            show()
        case 6: settings()
        case 7: m.data.preferences.paused.toggle()
        default: NSApp.terminate(nil)
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        dropdown?.stop()
        aura?.hide()
        if !debugMode { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
    }
}
