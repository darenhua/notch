import AppKit
import Foundation

enum AssistantHost: String, Codable, CaseIterable, Identifiable, Sendable {
    case claude, codex
    var id: String { rawValue }
    var title: String { self == .claude ? "Claude Code" : "Codex" }
    var adapter: any AssistantAdapter {
        switch self {
        case .claude: ClaudeCodeAdapter()
        case .codex: CodexAdapter()
        }
    }
}
extension Preferences {
    var host: AssistantHost { assistantHost ?? .claude }
    func path(for host: AssistantHost) -> String {
        host == .codex ? codexExecutable ?? "" : executable
    }
}

struct CLIStatus: Equatable, Sendable {
    let ready: Bool
    let message: String
}

protocol AssistantAdapter: Sendable {
    var host: AssistantHost { get }
    var statusArguments: [String] { get }
    func loginArguments(device: Bool) -> [String]
    func status(exit: Int32, bytes: Data) -> CLIStatus
    func arguments(directory: URL, context: Data) throws -> [String]
    func response(directory: URL, bytes: Data) throws -> String
}

struct ClaudeCodeAdapter: AssistantAdapter {
    let host = AssistantHost.claude
    let statusArguments = ["auth", "status", "--json"]
    func loginArguments(device: Bool) -> [String] { ["auth", "login"] }
    func status(exit: Int32, bytes: Data) -> CLIStatus {
        guard let reply = try? JSONSerialization.jsonObject(with: bytes) as? Object,
            let loggedIn = reply["loggedIn"] as? Bool
        else {
            return CLIStatus(ready: false, message: "Update Claude Code to check sign-in.")
        }
        let ready = loggedIn && exit == 0
        let label: String
        switch reply.text("authMethod") {
        case "claude.ai": label = "Claude.ai"
        case "api_key", "api_key_helper": label = "API key"
        case "oauth_token": label = "OAuth"
        default: label = "Claude Code"
        }
        return CLIStatus(ready: ready, message: ready ? "Signed in with " + label : "Sign in to Claude Code.")
    }
    func arguments(directory: URL, context: Data) throws -> [String] {
        let snapshot = directory.appendingPathComponent("context.json")
        try context.write(to: snapshot, options: .atomic)
        guard let app = Bundle.main.executablePath else { throw CueError("Can't locate the Cue helper.") }
        let server: Object = [
            "type": "stdio", "command": app, "args": ["--cue-context"],
            "env": ["CUE_SNAPSHOT": snapshot.path, "CUE_DIGEST": ContextServer.digest(context)],
        ]
        let config = try JSONSerialization.data(withJSONObject: ["mcpServers": ["cue": server]])
        let file = directory.appendingPathComponent("mcp.json")
        try config.write(to: file)
        return [
            "-p", "--output-format", "json", "--no-session-persistence", "--no-chrome",
            "--disable-slash-commands", "--setting-sources", "", "--strict-mcp-config", "--mcp-config", file.path,
            "--permission-mode", "dontAsk", "--tools", "", "--allowedTools", "mcp__cue__read_context",
            "--system-prompt",
            "You are Cue’s planning assistant. Use only the supplied snapshot or its read-only Cue tool. No external operations. Return only the specified output.",
        ]
    }
    func response(directory: URL, bytes: Data) throws -> String {
        guard let reply = try JSONSerialization.jsonObject(with: bytes) as? Object, !reply.flag("is_error"),
            let message = reply.text("result").nonempty
        else { throw CueError("Claude Code returned no draft. Your work is unchanged.") }
        return message
    }
}

struct CodexAdapter: AssistantAdapter {
    let host = AssistantHost.codex
    let statusArguments = ["login", "status"]
    func loginArguments(device: Bool) -> [String] { device ? ["login", "--device-auth"] : ["login"] }
    func status(exit: Int32, bytes: Data) -> CLIStatus {
        let text = String(decoding: bytes, as: UTF8.self).lowercased()
        let label = text.contains("chatgpt") ? "ChatGPT" : (text.contains("api key") ? "API key" : "Codex")
        return CLIStatus(ready: exit == 0, message: exit == 0 ? "Signed in with " + label : "Sign in to Codex.")
    }
    func arguments(directory: URL, context: Data) throws -> [String] {
        // Snapshot goes over stdin. Skip personal tool configuration, command
        // execution and plugins. The CLI continues to own its existing login.
        [
            "exec", "--ephemeral", "--skip-git-repo-check", "--ignore-user-config",
            "--sandbox", "read-only", "--disable", "shell_tool", "--disable", "plugins",
            "--disable", "hooks", "--disable", "multi_agent", "-c", "web_search=\"disabled\"",
            "--output-last-message", directory.appendingPathComponent("answer").path, "-",
        ]
    }
    func response(directory: URL, bytes: Data) throws -> String {
        guard
            let message = try? String(contentsOf: directory.appendingPathComponent("answer"), encoding: .utf8)
                .clean,
            !message.isEmpty
        else { throw CueError("Codex returned no draft. Your work is unchanged.") }
        return message
    }
}

enum AssistantCLI {
    static func executable(_ host: AssistantHost, path: String) throws -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let roots = [
            home + "/.local/bin", home + "/.volta/bin", home + "/.bun/bin", "/opt/homebrew/bin", "/usr/local/bin",
        ]
        let candidates =
            path.clean.isEmpty
            ? roots.map { $0 + "/" + host.rawValue } : [(path.clean as NSString).expandingTildeInPath]
        let fm = FileManager.default
        for name in candidates where name.hasPrefix("/") && !name.contains("\n") {
            var directory: ObjCBool = false
            if fm.fileExists(atPath: name, isDirectory: &directory), !directory.boolValue,
                fm.isExecutableFile(atPath: name)
            {
                return URL(fileURLWithPath: name)
            }
        }
        throw CueError("Install " + host.title + " or choose its executable path.")
    }

    static func environment(_ executable: URL) -> [String: String] {
        var env = ProcessInfo.processInfo.environment.filter {
            ["HOME", "USER", "LOGNAME", "LANG", "TMPDIR", "SHELL"].contains($0.key)
        }
        env["PATH"] =
            executable.deletingLastPathComponent().path + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env["DISABLE_AUTOUPDATER"] = "1"
        return env
    }
    static func run(_ process: Process, timeout: TimeInterval, host: AssistantHost) throws {
        let signal = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in signal.signal() }
        try process.run()
        if signal.wait(timeout: .now() + timeout) == .timedOut {
            if process.isRunning { process.terminate() }
            throw CueError(host.title + " timed out. Your draft and notes are safe.")
        }
    }

    static func check(_ host: AssistantHost, path: String) throws -> CLIStatus {
        let driver = host.adapter
        let file = try executable(host, path: path)
        let proc = Process()
        proc.executableURL = file
        proc.arguments = driver.statusArguments
        proc.environment = environment(file)
        proc.currentDirectoryURL = FileManager.default.temporaryDirectory
        proc.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        // Status can contain an email address. Parse in memory and expose only
        // the sign-in method. No CLI output or login code goes into the database.
        proc.standardOutput = pipe
        proc.standardError = host == .codex ? pipe : FileHandle.nullDevice
        try run(proc, timeout: 16, host: host)
        let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
        return driver.status(exit: proc.terminationStatus, bytes: bytes)
    }

    /// Use the CLI's own interactive terminal for the browser fallback code.
    /// Never parse a user-entered code, copy a token or export a login file.
    @MainActor static func login(_ host: AssistantHost, path: String, device: Bool) async throws {
        let file = try executable(host, path: path)
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("CueSignIn-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let url = dir.appendingPathComponent("Connect " + host.title + ".command")
        func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let command = ([file.path] + host.adapter.loginArguments(device: device)).map(quote).joined(separator: " ")
        let script = """
            #!/bin/sh
            cd "$HOME" || exit 1
            /bin/rm -f "$0"
            /bin/rmdir \(quote(dir.path)) 2>/dev/null
            \(command)
            if [ "$?" -eq 0 ]; then
              printf '\\nSign-in complete. Return to Cue to check the connection.\\n'
            fi
            """
        do {
            try Data(script.utf8).write(to: url, options: .withoutOverwriting)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
            else {
                throw CueError(
                    "Open Terminal and run " + host.rawValue + " "
                        + host.adapter.loginArguments(device: device).joined(separator: " ") + ".")
            }
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: terminal, configuration: .init())
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
    }
}

extension Planner {
    func checkAssistant(_ host: AssistantHost) {
        guard !checkingHosts.contains(host) else { return }
        let path = data.preferences.path(for: host)
        checkingHosts.insert(host)
        Task {
            defer { checkingHosts.remove(host) }
            let status: CLIStatus
            do {
                status = try await Task.detached(priority: .userInitiated) {
                    try AssistantCLI.check(host, path: path)
                }.value
            } catch { status = CLIStatus(ready: false, message: error.localizedDescription) }
            if data.preferences.path(for: host) == path { hostStatus[host] = status }
        }
    }
    func signIn(_ host: AssistantHost, device: Bool = false) {
        let path = data.preferences.path(for: host)
        Task {
            do {
                signingInHost = host
                try await AssistantCLI.login(host, path: path, device: device)
            } catch {
                signingInHost = nil
                self.error = error.localizedDescription
            }
        }
    }
}
