import AppKit

@main enum CueApplication {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--cue-context") {
            ContextServer.run()
            return
        }
        #if DEBUG
            if CommandLine.arguments.contains("--check-logins") {
                for host in AssistantHost.allCases {
                    do {
                        let result = try AssistantCLI.check(host, path: "")
                        print(host.title, result.message)
                    } catch { print(host.title, error.localizedDescription) }
                }
                return
            }
        #endif
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
