import AppKit
import Network

/// The only client information that can be embedded in a release is a public
/// identifier. A private installation can override it without rebuilding.
struct OAuthRegistration {
    var googleID = ""
    var googleSecret = ""
    var linearID = ""
    static let linearRedirect = "http://127.0.0.1:53682/callback"
    static let googleScopes = [
        "calendar.app.created", "calendar.events.freebusy", "calendar.calendarlist.readonly",
    ]
    .map { "https://www.googleapis.com/auth/" + $0 }
    static let linearScopes = ["read", "write"]

    static func configured(bundle: Bundle = .main) -> Self {
        var fields = [String: String]()
        for name in ["CUE_GOOGLE_CLIENT_ID", "CUE_LINEAR_CLIENT_ID"] {
            if let value = bundle.object(forInfoDictionaryKey: name) as? String, !value.contains("$(") {
                fields[name] = value.clean
            }
        }
        // Finder launches don't inherit the user's shell environment.
        let home = FileManager.default.homeDirectoryForCurrentUser
        let path = home.appendingPathComponent("Library/Application Support/Cue/.env")
        if let contents = try? String(contentsOf: path, encoding: .utf8) {
            for line in contents.split(whereSeparator: \.isNewline) {
                let pair = line.split(separator: "=", maxSplits: 1)
                guard pair.count == 2 else { continue }
                let name = String(pair[0]).clean
                guard ["CUE_GOOGLE_CLIENT_ID", "CUE_LINEAR_CLIENT_ID", "CUE_GOOGLE_CLIENT_SECRET"].contains(name)
                else { continue }
                let value = String(pair[1]).clean.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !value.isEmpty { fields[name] = value }
            }
        }
        return Self(
            googleID: fields["CUE_GOOGLE_CLIENT_ID"] ?? "", googleSecret: fields["CUE_GOOGLE_CLIENT_SECRET"] ?? "",
            linearID: fields["CUE_LINEAR_CLIENT_ID"] ?? "")
    }
    static func validate(_ id: String, for provider: Integration) throws {
        switch provider {
        case .google:
            guard
                id.range(of: #"^[A-Za-z0-9_-]+\.apps\.googleusercontent\.com$"#, options: .regularExpression)
                    != nil
            else {
                throw CueError(
                    "Use the public Desktop client ID ending in .apps.googleusercontent.com or import the downloaded JSON."
                )
            }
        case .linear:
            guard !id.lowercased().hasPrefix("lin_"),
                id.range(of: #"^[A-Za-z0-9_-]{4,256}$"#, options: .regularExpression) != nil
            else {
                throw CueError(
                    "Enter a public Linear app client ID. Personal API keys belong in the secure field below.")
            }
        default:
            throw CueError("This connection does not use a browser client ID.")
        }
    }
    static func desktop(_ data: Data) throws -> Self {
        guard data.count < 65536, let json = try? JSONSerialization.jsonObject(with: data) as? Object,
            let id = json.object("installed").text("client_id").nonempty,
            id.hasSuffix(".apps.googleusercontent.com")
        else { throw CueError("Choose the Google OAuth JSON downloaded for a Desktop app.") }
        try validate(id, for: .google)
        return Self(googleID: id, googleSecret: json.object("installed").text("client_secret"))
    }
}

struct AuthorizationRequest {
    let provider: Integration
    let client: String
    let challenge: String
    let state: String
    let port: UInt16
    var host: String { "127.0.0.1:\(port)" }
    var path: String { provider == .google ? "/" : "/callback" }
    var callback: String { "http://" + host + path }
    func url() throws -> URL {
        guard provider == .google || provider == .linear else {
            throw CueError("This connection does not use browser sign-in.")
        }
        let google = provider == .google
        let endpoint =
            google ? "https://accounts.google.com/o/oauth2/v2/auth" : "https://linear.app/oauth/authorize"
        var parts = URLComponents(string: endpoint)!
        let scope =
            google
            ? OAuthRegistration.googleScopes.joined(separator: " ")
            : OAuthRegistration.linearScopes.joined(separator: ",")
        var params = [
            "client_id": client, "redirect_uri": callback, "response_type": "code",
            "state": state, "code_challenge_method": "S256", "code_challenge": challenge, "scope": scope,
        ]
        if google {
            params["access_type"] = "offline"
            params["prompt"] = "consent"
        }
        parts.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts.url else { throw CueError("Couldn’t build the sign-in link.") }
        return url
    }
    /// Require the active callback and exactly one response. Ignore stale or
    /// malformed requests so they cannot consume an unrelated login attempt.
    func result(_ target: String) -> Result<String, Error>? {
        guard target.hasPrefix(callback + "?"), let parts = URLComponents(string: target),
            parts.host == "127.0.0.1", parts.port == Int(port), parts.path == path, parts.fragment == nil,
            let items = parts.queryItems
        else { return nil }
        let states = items.filter { $0.name == "state" }
        let responses = items.filter { $0.name == "error" || $0.name == "code" }
        guard states.count == 1, states[0].value == state, responses.count == 1,
            let value = responses[0].value?.nonempty
        else { return nil }
        if responses[0].name == "error" {
            return .failure(
                CueError(
                    value == "access_denied"
                        ? "Sign-in was cancelled. No changes were made."
                        : "The provider declined this sign-in. Check the registered client and try again."))
        }
        return .success(value)
    }
}

@MainActor final class OAuthListener {
    typealias Response = (String, String)
    private var listener: NWListener?
    private var waiting: CheckedContinuation<Response, Error>?
    private var timeout: Task<Void, Never>?
    private var current: AuthorizationRequest?
    private var connections = [ObjectIdentifier: NWConnection]()
    var open: (URL) -> Bool = { NSWorkspace.shared.open($0) }
    var onWaiting: ((Bool) -> Void)?
    private func finish(_ response: Result<Response, Error>) {
        listener?.cancel()
        listener = nil
        for socket in connections.values { socket.cancel() }
        connections.removeAll()
        timeout?.cancel()
        timeout = nil
        current = nil
        let callback = waiting
        waiting = nil
        onWaiting?(false)
        callback?.resume(with: response)
    }
    func cancel() {
        guard waiting != nil else { return }
        finish(.failure(CueError("Sign-in cancelled.")))
    }
    func reopen() {
        if let request = current, let url = try? request.url() { _ = open(url) }
    }
    func acceptRedirect(_ text: String) throws {
        guard let request = current, let response = request.result(text.clean) else {
            throw CueError(
                "This is not the return address for the current sign-in. Copy the full URL from this browser attempt."
            )
        }
        finish(response.map { ($0, request.callback) })
    }
    private func receive(_ connection: NWConnection, partial: Data = Data()) {
        let key = ObjectIdentifier(connection)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, done, error in
            Task { @MainActor in
                guard let self, let request = self.current, self.connections[key] === connection,
                    let data, error == nil, partial.count + data.count <= 16384
                else {
                    self?.connections[key] = nil
                    connection.cancel()
                    return
                }
                let bytes = partial + data
                let http = String(decoding: bytes, as: UTF8.self)
                if !http.contains("\r\n\r\n") && !done {
                    self.receive(connection, partial: bytes)
                    return
                }
                let lines = http.components(separatedBy: "\r\n")
                let line = lines.first?.components(separatedBy: " ") ?? []
                let hosts = lines.dropFirst().prefix(while: { !$0.isEmpty }).filter {
                    $0.lowercased().hasPrefix("host:")
                }
                var result: Result<String, Error>?
                if line.count == 3, line[0] == "GET", line[1].hasPrefix("/"), line[2].hasPrefix("HTTP/1."),
                    hosts.count == 1, String(hosts[0].dropFirst(5)).clean == request.host
                {
                    result = request.result("http://" + request.host + line[1])
                }
                let body: String
                switch result {
                case .success: body = "Return to Cue to finish connecting. You can close this tab."
                case .failure: body = "Connection declined. You can return to Cue."
                case nil: body = "This link is not for the current sign-in. Return to Cue and try again."
                }
                let status = result == nil ? "400 Bad Request" : "200 OK"
                let reply =
                    "HTTP/1.1 \(status)\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nContent-Security-Policy: default-src 'none'\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\nContent-Length: \(body.utf8.count)\r\n\r\n"
                    + body
                self.connections[key] = nil
                connection.send(
                    content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
                if let result { self.finish(result.map { ($0, request.callback) }) }
            }
        }
    }
    func code(provider: Integration, client: String, challenge: String) async throws -> Response {
        try Task.checkCancellation()
        guard waiting == nil else { throw CueError("Finish the current sign-in first.") }
        let parameters = NWParameters.tcp
        let port: NWEndpoint.Port = provider == .google ? .any : 53682
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
        let server = try NWListener(using: parameters)
        listener = server
        return try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            server.newConnectionHandler = { [weak self, weak server] socket in
                Task { @MainActor in
                    guard let self, let server, self.listener === server, self.connections.count < 12 else {
                        socket.cancel()
                        return
                    }
                    let key = ObjectIdentifier(socket)
                    self.connections[key] = socket
                    socket.start(queue: .main)
                    self.receive(socket)
                    Task { [weak self, socket] in
                        try? await Task.sleep(nanoseconds: 5_000_000_000)
                        if self?.connections[key] === socket {
                            self?.connections[key] = nil
                            socket.cancel()
                        }
                    }
                }
            }
            server.stateUpdateHandler = { [weak self, weak server] status in
                Task { @MainActor in
                    guard let self, let server, self.listener === server else { return }
                    switch status {
                    case .ready:
                        guard self.current == nil, let port = server.port else { return }
                        let request = AuthorizationRequest(
                            provider: provider, client: client, challenge: challenge, state: UUID().uuidString,
                            port: port.rawValue)
                        if provider == .linear && request.callback != OAuthRegistration.linearRedirect {
                            self.finish(
                                .failure(
                                    CueError(
                                        "Linear needs the registered callback port 53682. Close other sign-in attempts first."
                                    )))
                            return
                        }
                        self.current = request
                        self.onWaiting?(true)
                        do {
                            guard self.open(try request.url()) else {
                                self.finish(
                                    .failure(
                                        CueError("Could not open your default browser. Try connecting again.")))
                                return
                            }
                        } catch { self.finish(.failure(error)) }
                    case .failed, .waiting:
                        self.finish(
                            .failure(
                                CueError(
                                    provider == .linear
                                        ? "Cannot open the Linear return address on port 53682. Close other sign-in attempts first."
                                        : "Cannot start a local Google callback. Try connecting again.")))
                    default: break
                    }
                }
            }
            timeout = Task { [weak self, weak server] in
                try? await Task.sleep(nanoseconds: 240_000_000_000)
                if !Task.isCancelled, let server, self?.listener === server {
                    self?.finish(.failure(CueError("Sign-in timed out. Connect again.")))
                }
            }
            server.start(queue: .main)
        }
    }
}
