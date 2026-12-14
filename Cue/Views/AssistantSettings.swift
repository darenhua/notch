import SwiftUI

struct AssistantSettings: View {
    @EnvironmentObject private var m: Planner
    private var selection: Binding<String> {
        Binding(
            get: { m.data.preferences.assistant ? m.data.preferences.host.rawValue : "local" },
            set: { value in
                var prefs = m.data.preferences
                if let host = AssistantHost(rawValue: value) {
                    prefs.assistantHost = host
                    prefs.assistant = true
                } else {
                    prefs.assistant = false
                }
                m.data.preferences = prefs
            })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(Color.lilac)
                Text("Planning assistant").font(.system(size: 16, weight: .semibold))
                Spacer()
                Picker("Use for planning and reflection", selection: selection) {
                    Text("Local").tag("local")
                    ForEach(AssistantHost.allCases) { host in Text(host.title).tag(host.rawValue) }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 314)
                    .disabled(m.generating)
            }
            Note(
                m.data.preferences.assistant
                    ? "When you ask, " + m.data.preferences.host.title
                        + " receives relevant plans, tickets, reports and notes. Your account’s usage limits apply. Review drafts in Cue before saving."
                    : "Local uses editable outlines offline. Checking sign-in doesn’t change your assistant or send a prompt."
            )
            ForEach(AssistantHost.allCases) { host in
                Rule()
                HostRow(host: host)
            }
        }.surface()
    }
}

private struct HostRow: View {
    let host: AssistantHost
    @EnvironmentObject private var m: Planner
    @State private var expanded = false
    private var path: Binding<String> {
        Binding(
            get: { m.data.preferences.path(for: host) },
            set: { text in
                m.hostStatus[host] = nil
                if host == .codex {
                    m.data.preferences.codexExecutable = text
                } else {
                    m.data.preferences.executable = text
                }
            })
    }
    var body: some View {
        let checking = m.checkingHosts.contains(host)
        let status = m.hostStatus[host]
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "terminal").foregroundStyle(Color.sub)
                VStack(alignment: .leading, spacing: 4) {
                    Text(host.title).fontWeight(.medium)
                    Text(
                        checking
                            ? "Checking sign-in…"
                            : m.signingInHost == host
                                ? "Finish sign-in in Terminal."
                                : status?.message ?? "Uses the CLI installed on this Mac."
                    )
                    .font(.system(size: 12)).foregroundStyle(status?.ready == true ? Color.mintCue : Color.sub)
                }
                Spacer()
                Tap("Check sign-in", "arrow.clockwise", .quiet, size: 28) { m.checkAssistant(host) }
                    .disabled(checking).accessibilityLabel("Check " + host.title + " sign-in")
                if status?.ready != true {
                    Tap("Sign in", "arrow.up.right", .soft, size: 28) { m.signIn(host) }
                        .disabled(checking || m.localDemo).accessibilityLabel("Sign in to " + host.title)
                }
                Tap("", expanded ? "chevron.up" : "chevron.down", .quiet, size: 28) { expanded.toggle() }
                    .accessibilityLabel(host.title + " options").help(host.title + " options")
            }
            if expanded {
                TextField("CLI path  ·  Detect automatically", text: path).cueInput().disabled(m.generating)
                Note(
                    host == .claude
                        ? "Sign in opens Claude Code in Terminal. If your browser shows a code, paste it at Claude’s prompt."
                        : "Sign in opens Codex in Terminal. Use a device code if your browser cannot return to the CLI."
                )
                HStack {
                    if status?.ready == true {
                        Tap("Sign in again", "arrow.up.right", .soft, size: 28) { m.signIn(host) }.disabled(
                            m.localDemo)
                    }
                    if host == .codex {
                        Tap("Use device code", "key", .soft, size: 28) { m.signIn(host, device: true) }.disabled(
                            m.localDemo)
                    }
                    Link(
                        "Installation guide",
                        destination: URL(
                            string: host == .codex
                                ? "https://developers.openai.com/codex/cli/"
                                : "https://code.claude.com/docs/en/setup")!)
                }
            }
        }
    }
}
