import Foundation
import PostHog

/// Authenticates first and verifies the provider's identity before replacing a
/// credential. Only the provider-specific adapter knows its discovery format.
@MainActor final class Connections {
    unowned let model: Planner
    let client: RemoteClient
    let adapters: Adapters
    private var task: Task<Void, Never>?
    var syncing: () -> Bool = { false }
    var sync: () -> Void = {}
    init(_ model: Planner, client: RemoteClient, adapters: Adapters) {
        self.model = model
        self.client = client
        self.adapters = adapters
    }
    func start() {
        let m = model
        let p = m.data.preferences
        for provider in [p.calendarProvider, p.projectProvider] {
            do {
                if provider.calendar, case .system(let granted, _) = try adapters.calendar(provider).authorization
                {
                    if p.systemLinked == true {
                        guard granted else {
                            throw CueError("Allow Calendar access in System Settings to reconnect.")
                        }
                        m.accountsReady.insert(provider)
                    }
                } else if !(provider.calendar ? p.calendarAccount : p.projectAccount).isEmpty,
                    try client.restore(provider)
                {
                    m.accountsReady.insert(provider)
                }
            } catch { m.availability[provider.slot] = error.localizedDescription }
        }
        m.onConnect = { [weak self] provider in self?.connect(provider, secret: "") }
        m.onCredential = { [weak self] provider, key in self?.connect(provider, secret: key) }
        client.oauth.onWaiting = { [weak m] waiting in
            if !waiting, m?.waitingForBrowser == true { m?.window?() }
            m?.waitingForBrowser = waiting
        }
        m.onReopenBrowser = { [weak self] in self?.client.oauth.reopen() }
        m.onRedirect = { [weak self] value in try self?.client.oauth.acceptRedirect(value) }
        m.onCancelConnect = { [weak self] in self?.cancel() }
        m.onDisconnect = { [weak self] in self?.disconnect($0) }
        m.onSystemDestination = { [weak self] key in self?.chooseCalendar(source: key) }
        m.onCalendar = { [weak self] in self?.chooseCalendar(source: nil) }
        m.onProject = { [weak self] id in self?.selectProject(id) }
    }
    func cancel() {
        task?.cancel()
        client.oauth.cancel()
    }
    func connect(_ provider: Integration, secret: String) {
        guard task == nil else {
            model.notify("Finish the current connection first.")
            return
        }
        let p = model.data.preferences
        let bound = provider.calendar ? !p.calendarAccount.isEmpty : !p.projectAccount.isEmpty
        let original = provider.calendar ? p.calendarProvider : p.projectProvider
        guard !bound || original == provider else {
            model.error =
                "Use a separate workspace for a different provider. Linked IDs stay with their original account."
            return
        }
        model.connecting = provider
        let id = model.clientID(provider)
        let registeredSecret =
            provider == .google && id == model.registration.googleID ? model.registration.googleSecret : ""
        let credential = secret.nonempty ?? registeredSecret
        task = Task {
            defer {
                model.connecting = nil
                task = nil
            }
            do {
                let grant: Grant?
                if provider.calendar, case .system(_, let request) = try adapters.calendar(provider).authorization
                {
                    try await request()
                    grant = nil
                } else {
                    grant = try await client.authorize(provider, client: id, secret: credential)
                }
                try Task.checkCancellation()
                if provider.calendar {
                    let result = try await adapters.calendar(provider).directory(grant: grant)
                    try Task.checkCancellation()
                    var updated = model.data.preferences
                    guard updated.calendarAccount.isEmpty || updated.calendarAccount == result.identity else {
                        throw CueError(
                            "Reconnect this workspace’s original calendar account, or start a separate workspace.")
                    }
                    if let grant { try client.install(grant, provider: provider) }
                    updated.calendarBackend = provider
                    updated.calendarAccount = result.identity
                    updated.systemLinked = grant == nil
                    if updated.calendars == ["primary"] {
                        updated.calendars = result.initialBusyIDs
                    }
                    if let existing = result.managed, updated.calendar.isEmpty {
                        updated.calendar = existing
                        updated.calendarName = model.profile.calendarName
                    }
                    model.calendars = result.names
                    model.calendarSources = result.sources
                    model.existingCalendars = result.existing
                    model.data.preferences = updated
                } else if let grant {
                    let identity = try await adapters.project(provider).identity(grant)
                    try Task.checkCancellation()
                    var updated = model.data.preferences
                    guard updated.projectAccount.isEmpty || updated.projectAccount == identity else {
                        throw CueError("Reconnect the original project account, or start a separate workspace.")
                    }
                    try client.install(grant, provider: provider)
                    updated.projectBackend = provider
                    updated.projectAccount = identity
                    model.data.preferences = updated
                }
                model.accountsReady.insert(provider)
                model.availability[provider.slot] = nil
                PostHogSDK.shared.capture(
                    "integration_connected",
                    properties: ["provider": provider.rawValue, "category": provider.slot])
                PostHogSDK.shared.logger?.info(
                    "integration connected",
                    attributes: ["provider": provider.rawValue, "category": provider.slot])
                model.notify("Connected " + provider.name + ".")
                sync()
            } catch {
                if Task.isCancelled {
                    model.notify("Sign-in cancelled.")
                } else {
                    model.error = error.localizedDescription
                }
            }
        }
    }
    func disconnect(_ provider: Integration) {
        guard task == nil && !syncing() else {
            model.notify("Wait for the current sync to finish.")
            return
        }
        do {
            if provider.calendar, case .system = try adapters.calendar(provider).authorization {
                model.data.preferences.systemLinked = false
            } else {
                try client.forget(provider)
            }
            model.accountsReady.remove(provider)
            model.availability[provider.slot] = nil
            if provider.calendar {
                model.calendars = [:]
                model.calendarSources = [:]
                model.existingCalendars = [:]
                if model.data.preferences.calendar.isEmpty {
                    model.data.preferences.calendarAccount = ""
                    model.data.preferences.calendarBackend = nil
                    model.data.preferences.calendars = ["primary"]
                }
            } else {
                model.projects = [:]
                model.teams = [:]
                model.owners = [:]
                if model.data.preferences.project.isEmpty {
                    model.data.preferences.projectAccount = ""
                    model.data.preferences.projectBackend = nil
                }
            }
            PostHogSDK.shared.capture(
                "integration_disconnected",
                properties: ["provider": provider.rawValue, "category": provider.slot])
            model.notify("Disconnected. Existing records stay on this Mac.")
        } catch { model.error = error.localizedDescription }
    }
    private func chooseCalendar(source: String?) {
        guard task == nil, model.calendarReady else { return }
        let provider = model.data.preferences.calendarProvider
        model.connecting = provider
        task = Task {
            defer {
                model.connecting = nil
                task = nil
            }
            do {
                let id = try await adapters.calendar(provider).useCalendar(source: source)
                try Task.checkCancellation()
                var w = model.data
                w.preferences.calendar = id
                w.preferences.calendarName =
                    source.flatMap { model.calendarSources[$0] }.map { model.profile.calendarName + " · " + $0 }
                    ?? model.profile.calendarName
                w.preferences.calendars.removeAll { $0 == id }
                w.syncToken = nil
                w.revision += 1
                model.data = w
                sync()
            } catch { if !Task.isCancelled { model.error = error.localizedDescription } }
        }
    }

    func selectProject(_ id: String) {
        guard !syncing(), task == nil else {
            model.notify("Let the current sync finish first.")
            return
        }
        guard model.projectReady, id.isEmpty || model.projects[id] != nil else {
            model.error = "Refresh your available projects and choose one from the list."
            return
        }
        var w = model.data
        guard w.preferences.project != id else { return }
        guard
            w.preferences.project.isEmpty
                || (!model.unresolved.contains(where: { !$0.isCalendar })
                    && !w.issues.values.contains(where: { $0.remoteID != nil })
                    && !w.days.values.contains(where: { $0.milestone.projectMilestoneID != nil }))
        else {
            model.error = "This project has linked work. Open a new workspace to keep the two projects separate."
            return
        }
        w.preferences.project = id
        w.preferences.projectName = model.projects[id] ?? ""
        w.preferences.team = ""
        w.preferences.publishReports = w.preferences.projectProvider.supportsDocuments && !id.isEmpty
        w.projectSync = nil
        w.revision += 1
        model.teams = [:]
        model.owners = [:]
        model.data = w
        sync()
    }
}
