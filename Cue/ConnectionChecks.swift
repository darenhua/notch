#if DEBUG
    import CryptoKit
    import Foundation

    /// Use a real loopback listener, a browser stand-in and no live credentials.
    final class TestCredentials: CredentialStore {
        var records = [Integration: Grant]()
        func put(_ grant: Grant, for provider: Integration) { records[provider] = grant }
        func get(_ provider: Integration) -> Grant? { records[provider] }
        func remove(_ provider: Integration) { records[provider] = nil }
    }

    extension Checks {
        static func oauth() async throws {
            for provider in [Integration.google, .linear] {
                let store = TestCredentials()
                let client = RemoteClient(vault: store)
                var link: URL?
                client.oauth.open = { url in
                    link = url
                    return true
                }
                let google = provider == .google
                let clientID = google ? "test.apps.googleusercontent.com" : "unit-client"
                let model = Planner(data: Workspace(), now: Date())
                model.registration = OAuthRegistration(
                    googleID: "test.apps.googleusercontent.com",
                    googleSecret: "desktop-only", linearID: "unit-client")
                let connections = Connections(model, client: client, adapters: .standard(client))
                connections.start()
                model.onConnect?(provider)
                defer { client.oauth.cancel() }
                for _ in 0..<120 where link == nil { try await Task.sleep(nanoseconds: 25_000_000) }
                guard let link, let query = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems
                else {
                    client.oauth.cancel()
                    throw CueError(model.error ?? "Local browser callback did not start.")
                }
                let auth = Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
                let callback = auth.text("redirect_uri")
                try require(
                    link.host == (google ? "accounts.google.com" : "linear.app") && auth["client_id"] == clientID
                        && auth["code_challenge_method"] == "S256" && auth["client_secret"] == nil
                        && !auth.text("state").isEmpty
                        && (google
                            ? callback.hasPrefix("http://127.0.0.1:") && auth["access_type"] == "offline"
                            : callback == OAuthRegistration.linearRedirect),
                    "native PKCE authorization request")
                var exchanges = 0
                var refreshes = 0
                client.transport = { request in
                    if request.url?.path.hasSuffix("/token") == true {
                        let fields = URLComponents(
                            string: "?" + String(decoding: request.httpBody!, as: UTF8.self))!.queryItems!
                        let form = Dictionary(uniqueKeysWithValues: fields.map { ($0.name, $0.value ?? "") })
                        try require(
                            request.url?.host == (google ? "oauth2.googleapis.com" : "api.linear.app")
                                && form["client_id"] == clientID
                                && form["client_secret"] == (google ? "desktop-only" : nil),
                            "token endpoint and client binding")
                        if form["grant_type"] == "refresh_token" {
                            try require(form["refresh_token"] == "initial-refresh", "reuse stored grant")
                            refreshes += 1
                            try await Task.sleep(nanoseconds: 15_000_000)
                            return ["access_token": "after", "expires_in": 3600.0, "refresh_token": "rotated"]
                        }
                        let digest = Data(SHA256.hash(data: Data(form.text("code_verifier").utf8))).urlSafe
                        try require(
                            form["redirect_uri"] == callback && form["code"] == "one+two/three"
                                && form["grant_type"] == "authorization_code" && digest == auth["code_challenge"],
                            "PKCE proof and redirect")
                        exchanges += 1
                        return [
                            "access_token": "before", "expires_in": 1.0, "refresh_token": "initial-refresh",
                            "scope": auth.text("scope"),
                        ]
                    }
                    if request.value(forHTTPHeaderField: "Authorization") == "Bearer before" {
                        try require(store.records.isEmpty, "check account identity before saving a credential")
                        if google {
                            try require(request.url?.lastPathComponent == "calendarList", "discover calendars")
                            return [
                                "items": [["id": "primary@example.test", "primary": true, "summary": "Primary"]]
                            ]
                        }
                        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! Object
                        try require(body.text("query").contains("viewer"), "verify Linear workspace")
                        return ["data": ["viewer": ["id": "person", "organization": ["id": "team"]]]]
                    }
                    try require(
                        request.value(forHTTPHeaderField: "Authorization") == "Bearer after", "use refreshed grant"
                    )
                    return ["ok": true]
                }
                let http = URLSession(configuration: .ephemeral)
                defer { http.invalidateAndCancel() }
                func status(_ end: String) async throws -> Int {
                    var request = URLRequest(url: URL(string: callback + end)!)
                    request.timeoutInterval = 4
                    let (_, response) = try await http.data(for: request)
                    return (response as! HTTPURLResponse).statusCode
                }
                let wrong = try await status("?code=bad&state=old")
                try require(wrong == 400 && exchanges == 0, "ignore stale state")
                let valid = try await status("?code=one%2Btwo%2Fthree&state=" + auth.text("state"))
                for _ in 0..<100 where model.connecting != nil { try await Task.sleep(nanoseconds: 10_000_000) }
                let identity =
                    google ? model.data.preferences.calendarAccount : model.data.preferences.projectAccount
                try require(
                    valid == 200 && exchanges == 1 && !model.waitingForBrowser
                        && store.records[provider]?.access == "before" && model.accountsReady.contains(provider)
                        && identity == (google ? "primary@example.test" : "team/person"),
                    "connect verified provider account")
                let url = URL(
                    string: google
                        ? "https://www.googleapis.com/calendar/v3/users/me/calendarList"
                        : "https://api.linear.app/graphql")!
                async let first = client.request(provider, url)
                async let second = client.request(provider, url)
                _ = try await (first, second)
                try require(
                    refreshes == 1 && store.records[provider]?.refresh == "rotated",
                    "single-flight refresh rotation")
                let next = RemoteClient(vault: store)
                try require(try next.restore(provider), "restore the rotated grant after relaunch")
                model.onDisconnect?(provider)
                try require(store.records.isEmpty && model.accountsReady.isEmpty, "disconnect")
                print(
                    "PASS", provider.name,
                    "PKCE loopback, stale state, account identity, refresh, restore and disconnect")
            }
        }
    }
#endif
