import SwiftUI

struct ReflectView: View {
    @EnvironmentObject private var m: Planner
    @State private var tab = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let block = m.research {
                HStack {
                    Menu {
                        ForEach(m.researchChoices) { b in
                            Button("\(Day.short(b.day)) · \(b.title)") {
                                m.session = UUID()
                                m.generating = false
                                m.researchID = b.id
                                tab = 0
                            }
                        }
                    } label: {
                        HStack {
                            Text(block.title).font(.system(size: 17, weight: .semibold))
                            Image(systemName: "chevron.down")
                        }
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    Spacer()
                    Tag(Day.short(block.day), .lilac, icon: "scope")
                    if let v = m.data.latest(block.day) { Tag("Based on " + v.folder, .sky) }
                }
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        Caption("What happened?")
                        Text(block.question?.nonempty ?? block.purpose).font(.system(size: 16, weight: .medium))
                            .lineSpacing(2).lineLimit(5)
                        ZStack(alignment: .topLeading) {
                            TextEditor(text: Binding(get: { m.reflection.text }, set: { m.setNotes($0) })).editor(
                                135)
                            if m.reflection.text.isEmpty {
                                Text("What did you try? What surprised you? A sentence is enough.")
                                    .font(.system(size: 14)).foregroundStyle(Color.muted)
                                    .padding(.horizontal, 17).padding(.vertical, 11).allowsHitTesting(false)
                            }
                        }
                        if let notes = block.notes?.nonempty { Note(notes, "note.text").lineLimit(3) }
                        ForEach((block.links ?? []).compactMap(\.webURL), id: \.self) { url in
                            Link(url.absoluteString, destination: url).lineLimit(1)
                        }
                        if let source = m.data.weeks[Day.monday(block.day)]?.sources.nonempty {
                            Note(source, "link").lineLimit(3)
                        }
                        HStack {
                            Note(
                                m.savingProblem == nil ? "Autosaved" : "Save failed",
                                m.savingProblem == nil ? "checkmark" : "exclamationmark.triangle")
                            Spacer()
                            Button("Details") { m.sheet = .block(block) }.buttonStyle(.plain).foregroundStyle(
                                Color.sky)
                        }
                    }.surface().frame(minWidth: 270, idealWidth: 320, maxWidth: 360)
                    VStack(alignment: .leading, spacing: 14) {
                        if let pair = m.reflection.preview {
                            Picker("Preview", selection: $tab) {
                                Text("Report").tag(0)
                                Text("Weekly spec").tag(1)
                                Text("Compare").tag(2)
                            }.labelsHidden().pickerStyle(.segmented)
                            if tab == 2 {
                                MarkdownDiff(
                                    before: m.data.latest(block.day)?.spec ?? m.data.weeks[Day.monday(block.day)]?
                                        .direction ?? block.purpose, after: pair.spec)
                            } else {
                                TextEditor(
                                    text: Binding(
                                        get: {
                                            tab == 0
                                                ? m.reflection.preview?.report ?? ""
                                                : m.reflection.preview?.spec ?? ""
                                        },
                                        set: { text in
                                            if tab == 0 {
                                                m.data.accounts[block.id]?.preview?.report = text
                                            } else {
                                                m.data.accounts[block.id]?.preview?.spec = text
                                            }
                                        })
                                ).editor(180).id(tab)
                            }
                            if m.reportDestination != nil {
                                Toggle(
                                    "Save report to " + m.data.preferences.projectLabel + " in Linear",
                                    isOn: Binding(
                                        get: { m.willPublishReport },
                                        set: { m.data.accounts[block.id]?.publishReport = $0 }
                                    )
                                ).toggleStyle(.checkbox).lineLimit(2)
                                Note(
                                    m.willPublishReport
                                        ? "Done shares the report with project members. Review any notes it quotes. Your original notes and weekly spec stay local."
                                        : "Done saves this edition on your Mac. You can share the report from History later."
                                )
                            } else if m.data.preferences.projectBound
                                && m.data.preferences.projectProvider.supportsDocuments
                            {
                                Note(
                                    "Linear is disconnected. Done saves this report locally. You can share it from History after reconnecting."
                                )
                            } else {
                                Note("Review both documents before Done. Editing your notes clears the preview.")
                            }
                        } else {
                            Spacer()
                            if m.generating { ProgressView().frame(maxWidth: .infinity) }
                            Empty(
                                "doc.on.doc", m.generating ? "Preparing the report" : "Report and weekly spec",
                                m.data.preferences.assistant
                                    ? "Reflect creates a draft of each document for review."
                                    : "Use a local report template and edit the outcome, or choose an assistant in Settings."
                            )
                            Spacer()
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).surface()
                }
                HStack {
                    Note("Done saves an immutable edition.", "lock")
                    Spacer()
                    Tap(m.reflection.preview == nil ? "Reflect" : "Reflect again", "sparkles") {
                        m.reflect()
                        tab = 0
                    }
                    .disabled(m.generating || m.reflection.text.clean.isEmpty)
                    Tap("Done", "checkmark", .primary) { m.previewOrCommit() }.disabled(m.generating)
                }
            } else {
                Spacer()
                Empty(
                    "scope", "No open research blocks",
                    "Add a research block to your plan, confirm it and return here to record what you tried.")
                HStack {
                    Spacer()
                    Tap("Open day", "calendar", .primary) { m.go(.day) }
                    Spacer()
                }
                Spacer()
            }
        }.padding(.horizontal, 26).padding(.bottom, 24)
    }
}

struct MarkdownDiff: View {
    var before: String
    var after: String
    var body: some View {
        ScrollView {
            let a = before.components(separatedBy: "\n")
            let b = after.components(separatedBy: "\n")
            let changes = b.difference(from: a)
            VStack(alignment: .leading, spacing: 9) {
                if changes.isEmpty { Note("The weekly outcome is unchanged.", "equal.circle") }
                ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
                    switch change {
                    case .insert(_, let text, _): line(text, true)
                    case .remove(_, let text, _): line(text, false)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func line(_ text: String, _ added: Bool) -> some View {
        let c: Color = added ? .mintCue : .danger
        return HStack(alignment: .firstTextBaseline) {
            Text(added ? "+" : "−").font(.system(size: 14, weight: .semibold, design: .monospaced))
            Text(text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }.foregroundStyle(c).padding(9).background(c.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
    }
}
struct HistoryView: View {
    @EnvironmentObject private var m: Planner
    @State private var tab = 0
    var body: some View {
        let sorted = m.data.editions.sorted {
            $0.completed > $1.completed || ($0.completed == $1.completed && $0.version > $1.version)
        }
        let chosen = sorted.first(where: { $0.id == m.editionID }) ?? sorted.first
        if let e = chosen {
            HStack(alignment: .top, spacing: 20) {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(sorted) { item in
                            Button {
                                m.editionID = item.id
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        Text(item.week).font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(Color.sub)
                                        Spacer()
                                        Tag(item.folder, .sky)
                                    }
                                    Text(item.title).fontWeight(.medium).multilineTextAlignment(.leading)
                                        .lineLimit(2)
                                    Note(item.completed.formatted(date: .abbreviated, time: .shortened))
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                                    .background(
                                        item.id == e.id ? Color.sky.opacity(0.12) : .clear,
                                        in: RoundedRectangle(cornerRadius: 12)
                                    )
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(width: 220)
                VStack(alignment: .leading, spacing: 15) {
                    HStack {
                        Text(e.title).font(.system(size: 18, weight: .semibold)).lineLimit(2)
                        Spacer()
                        Tap("Export", "square.and.arrow.up") { m.onExport?(e) }
                    }
                    Picker("Document", selection: $tab) {
                        Text("Report").tag(0)
                        Text("Weekly spec").tag(1)
                        Text("Original notes").tag(2)
                    }.pickerStyle(.segmented).labelsHidden()
                    ScrollView {
                        Text(verbatim: tab == 0 ? e.report : tab == 1 ? e.spec : e.input)
                            .font(.system(size: 14)).lineSpacing(5).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(6)
                    }
                    Rule()
                    HStack {
                        Note(e.id + "  ·  Read only", "lock")
                        Spacer()
                        if e.version > 0 { ReportStatus(edition: e).id(e.id) }
                    }
                }.surface()
            }.padding(.horizontal, 26).padding(.bottom, 24)
        } else {
            Empty(
                "clock.arrow.circlepath", "A record of what changed",
                "Your weekly direction and committed reflections will appear here."
            )
            .frame(maxHeight: .infinity)
        }
    }
}

private struct ReportStatus: View {
    @EnvironmentObject private var m: Planner
    let edition: Edition
    @State private var destination: ReportDestination?
    var body: some View {
        let prefs = m.data.preferences
        let item =
            m.data.reportWrite(edition, project: prefs.project, account: prefs.projectAccount)
            ?? m.data.journal.last(where: { $0.editionID == edition.id && $0.kind == .document })
        Group {
            if let item {
                if item.status == .verified, let link = item.remoteURL?.webURL {
                    Link(destination: link) { Label("Open Linear document", systemImage: "arrow.up.right.square") }
                        .foregroundStyle(Color.sky)
                } else {
                    Tap(
                        item.status == .failed ? "Report needs attention" : "Report in Sync",
                        "arrow.triangle.2.circlepath"
                    ) { m.go(.sync) }
                }
            } else if let target = m.reportDestination {
                Tap("Save report to Linear", "doc.badge.plus") { destination = target }
            }
        }
        .confirmationDialog(
            "Share this report with " + prefs.projectLabel + "?",
            isPresented: Binding(
                get: { destination != nil }, set: { if !$0 { destination = nil } }), titleVisibility: .visible,
            presenting: destination
        ) { target in
            Button("Create Linear document") { m.publishReport(edition, destination: target) }
        } message: { _ in
            Text(
                "Project members can read the Report tab, including any notes quoted there. Cue won’t attach the original notes or weekly spec."
            )
        }
    }
}
