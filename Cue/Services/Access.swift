import AppKit
import CryptoKit
import Foundation
import Security

typealias Object = [String: Any]
extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String { self[key] as? String ?? "" }
    func object(_ key: String) -> Object { self[key] as? Object ?? [:] }
    func objects(_ key: String) -> [Object] { self[key] as? [Object] ?? [] }
    func rows(_ key: String) -> [Object] { object(key).objects("nodes") }
    func flag(_ key: String) -> Bool { self[key] as? Bool ?? false }
}
struct APIError: LocalizedError {
    var status: Int
    var reason: String
    var retryAfter: TimeInterval?
    var errorDescription: String? { reason }
    var temporary: Bool { status == 429 || status == 408 || status >= 500 }
}

struct Grant: Codable {
    var access: String
    var refresh: String?
    var expires: Date?
    var client: String?
    var secret: String?
    var personal = false
    func authorization(_ provider: Integration) -> String {
        personal && provider == .linear ? access : "Bearer " + access
    }
}
protocol CredentialStore {
    func put(_ grant: Grant, for provider: Integration) throws
    func get(_ provider: Integration) throws -> Grant?
    func remove(_ provider: Integration) throws
}

struct Vault: CredentialStore {
    var namespace = ""
    private func query(_ provider: Integration) -> Object {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.cueplan.mac.credentials",
            kSecAttrAccount as String: namespace + provider.rawValue,
        ]
    }
    func put(_ grant: Grant, for provider: Integration) throws {
        var q = query(provider)
        let value: Object = [kSecValueData as String: try JSON.encode(grant)]
        let status = SecItemUpdate(q as CFDictionary, value as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw CueError("Keychain refused to update this connection.") }
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        q.merge(value) { _, b in b }
        guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else {
            throw CueError("Unable to store this connection in Keychain.")
        }
    }
    func get(_ provider: Integration) throws -> Grant? {
        var q = query(provider)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw CueError("Unlock Keychain to reconnect \(provider.rawValue).")
        }
        return try JSON.decode(Grant.self, data)
    }
    func remove(_ provider: Integration) throws {
        let status = SecItemDelete(query(provider) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw CueError("Unable to remove this credential from Keychain.")
        }
    }
}

extension Data {
    var urlSafe: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
@MainActor final class RemoteClient {
    let oauth = OAuthListener()
    private let vault: any CredentialStore
    init(vault: any CredentialStore = Vault()) { self.vault = vault }
    private var grants = [Integration: Grant]()
    private var refreshes = [Integration: Task<Grant, Error>]()
    private let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    #if DEBUG
        var mock: ((URLRequest) throws -> Object)?
        var transport: ((URLRequest) async throws -> Object)?
    #endif
    func restore(_ provider: Integration) throws -> Bool {
        grants[provider] = try vault.get(provider)
        return grants[provider] != nil
    }
    func forget(_ provider: Integration) throws {
        refreshes[provider]?.cancel()
        refreshes[provider] = nil
        try vault.remove(provider)
        grants[provider] = nil
    }
    func install(_ grant: Grant, provider: Integration) throws {
        try vault.put(grant, for: provider)
        grants[provider] = grant
    }

    func authorize(_ provider: Integration, client: String, secret: String) async throws -> Grant {
        if provider == .linear || provider == .todoist, let key = secret.nonempty {
            return Grant(access: key, personal: true)
        }
        guard provider == .google || provider == .linear else {
            throw CueError("Supply the selected account credential.")
        }
        guard let id = client.nonempty else { throw CueError("Add a client ID first.") }
        try OAuthRegistration.validate(id, for: provider)
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw CueError("Cannot create a sign-in request.")
        }
        let verifier = Data(bytes).urlSafe
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).urlSafe
        let (code, callback) = try await oauth.code(provider: provider, client: id, challenge: challenge)
        return try await exchange(
            provider,
            base: Grant(
                access: "", client: id,
                secret: secret.nonempty
                    ?? (provider == .google && grants[provider]?.client == id ? grants[provider]?.secret : nil)),
            params: [
                "code": code, "code_verifier": verifier, "redirect_uri": callback,
                "grant_type": "authorization_code",
            ])
    }
    private func exchange(_ provider: Integration, base: Grant, params: [String: String]) async throws -> Grant {
        guard provider == .google || provider == .linear else {
            throw CueError("Use this provider’s own sign-in flow.")
        }
        let url = URL(
            string: provider == .google
                ? "https://oauth2.googleapis.com/token" : "https://api.linear.app/oauth/token")!
        var body = params
        body["client_id"] = base.client
        if provider == .google { body["client_secret"] = base.secret }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.~"))
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = Data(
            body.map { key, value in
                key + "=" + (value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
            }.joined(separator: "&").utf8)
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let reply = try await perform(req)
        guard let access = reply.text("access_token").nonempty else {
            throw CueError("Sign-in failed. Reconnect the account.")
        }
        if let raw = reply["scope"] {
            let permitted =
                (raw as? [String])
                ?? (raw as? String ?? "").split { $0 == "," || $0.isWhitespace }.map(String.init)
            let required = provider == .google ? OAuthRegistration.googleScopes : OAuthRegistration.linearScopes
            guard Set(required).isSubset(of: Set(permitted)) else {
                throw CueError("Some permissions are missing. Reconnect and allow the requested access.")
            }
        }
        var g = base
        g.access = access
        g.refresh = reply.text("refresh_token").nonempty ?? base.refresh
        guard g.refresh?.nonempty != nil else {
            throw CueError("Offline access wasn’t granted. Reconnect to keep this account signed in.")
        }
        g.expires = Date().addingTimeInterval(reply["expires_in"] as? Double ?? 3600)
        return g
    }
    private func grant(_ provider: Integration, force: Bool = false) async throws -> Grant {
        guard let current = grants[provider] else {
            throw CueError("Connect \(provider.rawValue.capitalized) in Settings.")
        }
        if current.personal || (!force && (current.expires?.timeIntervalSinceNow ?? 0) > 90) { return current }
        if let task = refreshes[provider] { return try await task.value }
        guard let refresh = current.refresh else {
            throw CueError("Reconnect \(provider.rawValue.capitalized) to refresh access.")
        }
        let task = Task<Grant, Error> {
            let next = try await exchange(
                provider, base: current, params: ["refresh_token": refresh, "grant_type": "refresh_token"])
            try Task.checkCancellation()
            try install(next, provider: provider)
            return next
        }
        refreshes[provider] = task
        defer { refreshes[provider] = nil }
        return try await task.value
    }

    func request(
        _ provider: Integration, _ url: URL, method: String = "GET", body: Object? = nil, etag: String? = nil,
        testing: Grant? = nil, form: [String: String]? = nil
    ) async throws -> Object {
        let hosts: [Integration: String] = [
            .google: "www.googleapis.com", .linear: "api.linear.app", .todoist: "api.todoist.com",
        ]
        guard let expected = hosts[provider], url.scheme == "https", url.host == expected, url.user == nil,
            url.password == nil, url.port == nil || url.port == 443
        else {
            throw CueError("Invalid provider address.")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        if let form {
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.~"))
            let encoded = form.map { key, value in
                key + "=" + (value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
            }.joined(separator: "&")
            req.httpBody = Data(encoded.utf8)
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        if let etag { req.setValue(etag, forHTTPHeaderField: "If-Match") }
        #if DEBUG
            if let mock { return try mock(req) }
        #endif
        let active: Grant
        if let testing { active = testing } else { active = try await grant(provider) }
        req.setValue(active.authorization(provider), forHTTPHeaderField: "Authorization")
        do { return try await perform(req) } catch let error as APIError
            where error.status == 401 && testing == nil && !active.personal
        {
            let renewed = try await grant(provider, force: grants[provider]?.access == active.access)
            req.setValue(renewed.authorization(provider), forHTTPHeaderField: "Authorization")
            return try await perform(req)
        }
    }
    private func perform(_ request: URLRequest) async throws -> Object {
        var req = request
        req.timeoutInterval = 15
        #if DEBUG
            if let transport { return try await transport(req) }
        #endif
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw CueError("No response from provider.") }
        let status = http.statusCode
        guard (200..<300).contains(status) else {
            if req.url?.path.hasSuffix("/token") == true,
                let json = try? JSONSerialization.jsonObject(with: data) as? Object
            {
                switch json.text("error") {
                case "invalid_grant":
                    throw APIError(
                        status: 401, reason: "This sign-in expired or was revoked. Connect the account again.")
                case "unauthorized_client", "invalid_client":
                    throw APIError(
                        status: 401,
                        reason:
                            "The OAuth client was rejected. Check the registered client ID, app type and desktop JSON."
                    )
                case "redirect_uri_mismatch":
                    throw CueError("The return URL doesn’t match this client. Check the OAuth registration.")
                default: break
                }
            }
            let text: String
            switch status {
            case 401, 403: text = "Permission denied. Reconnect with the required account scopes."
            case 400: text = "The provider rejected this request. Check the connection and selected records."
            case 404: text = "The requested record was not found."
            case 409, 412: text = "This record changed. Refresh the latest version."
            case 429: text = "Rate limited. Cue will retry later."
            default: text = "The provider is unavailable."
            }
            throw APIError(
                status: status, reason: "\(text) (\(status))",
                retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init))
        }
        if data.isEmpty { return [:] }
        guard let json = try JSONSerialization.jsonObject(with: data) as? Object else {
            throw CueError("Invalid provider response.")
        }
        return json
    }
}
