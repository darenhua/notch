import PostHog
import SwiftUI

extension Pair {
    static func parse(_ output: String, parent: Int, revision: Int) throws -> Pair {
        let text = output.replacingOccurrences(of: "\r\n", with: "\n").clean
        let lines = text.components(separatedBy: "\n")
        let delimiters = lines.indices.filter { lines[$0] == "<!-- CUE-SPEC -->" }
        guard delimiters.count == 1, let index = delimiters.first, !text.hasPrefix("\u{60}\u{60}\u{60}"),
            !text.hasSuffix("\u{60}\u{60}\u{60}"),
            let report = lines[..<index].joined(separator: "\n").nonempty,
            let spec = lines[(index + 1)...].joined(separator: "\n").nonempty
        else {
            throw CueError(
                "The reply needs a report and a complete weekly spec. Your notes are safe. Try Reflect again.")
        }
        return Pair(report: report, spec: spec, parent: parent, revision: revision)
    }
}

extension Workspace {
    func reportWrite(_ edition: Edition, project: String, account: String) -> WriteItem? {
        journal.first {
            $0.kind == .document && $0.editionID == edition.id
                && $0.destination == project && $0.account == account
        }
    }

    // The immutable manifest records exactly what Done authorized. Recover a
    // missing outbox row after a crash without enrolling any older reports.
    mutating func queueReport(_ edition: Edition, to destination: ReportDestination) {
        guard destination.provider.supportsDocuments, edition.version > 0, !destination.account.isEmpty,
            !destination.project.isEmpty,
            reportWrite(edition, project: destination.project, account: destination.account) == nil
        else { return }
        let title = String(edition.title.components(separatedBy: .newlines).joined(separator: " ").prefix(145))
        journal.append(
            WriteItem(
                batch: UUID().uuidString, kind: .document, account: destination.account,
                destination: destination.project, remoteID: destination.documentID, adapter: destination.provider,
                editionID: edition.id, documentTitle: "Research · " + title + " · " + edition.id))
    }
}

extension Planner {
    var reportDestination: ReportDestination? {
        let p = data.preferences
        guard projectReady, p.projectBound, p.projectProvider.supportsDocuments else { return nil }
        return ReportDestination(provider: p.projectProvider, account: p.projectAccount, project: p.project)
    }
    var willPublishReport: Bool {
        reportDestination != nil && (reflection.publishReport ?? data.preferences.publishReports ?? false)
    }
    func publishReport(_ edition: Edition, destination: ReportDestination) {
        guard savingProblem == nil, let current = reportDestination, current.provider == destination.provider,
            current.account == destination.account,
            current.project == destination.project, edition.version > 0,
            data.editions.contains(edition)
        else {
            error = "The project or report changed. Review the destination before sharing."
            return
        }
        data.queueReport(edition, to: destination)
        onConfirm?()
        notify("Queued the reviewed report for " + data.preferences.projectLabel + ".")
    }

    var reflection: Reflection {
        guard let id = researchID else { return Reflection() }
        return data.accounts[id] ?? Reflection()
    }

    func setNotes(_ text: String) {
        guard let id = researchID else { return }
        var r = reflection
        if r.text != text {
            r.text = text
            r.revision += 1
            r.preview = nil
            data.accounts[id] = r
        }
    }
    func saveDirection(_ date: String, direction: String, sources: String) throws {
        let m = Day.monday(date)
        var info = data.weeks[m] ?? WeekInfo()
        let title = direction.clean
        guard !title.isEmpty else { throw CueError("Describe what you want to accomplish by Saturday.") }
        if data.latest(date) == nil {
            let e = Edition(
                week: Day.weekID(date), blockID: "intent", title: "Weekly direction", completed: now, version: 0,
                parent: nil, sources: [], input: title, report: "Original weekly direction.", spec: title)
            try onCommit?(e)
            data.editions.append(e)
        }
        info.direction = title
        info.sources = sources.clean
        data.weeks[m] = info
        data.revision += 1
    }
    func reflect() {
        guard let b = research, let text = reflection.text.nonempty else {
            error = "Write a sentence about what happened first."
            return
        }
        if data.preferences.assistant {
            prepare?("reflect")
            return
        }
        let parent = data.latest(b.day)
        let spec = parent?.spec ?? data.weeks[Day.monday(b.day)]?.direction.nonempty ?? b.purpose
        let report = """
            # \(b.title)

            ## What happened
            \(text)

            ## What this informs
            \(b.question?.nonempty ?? b.purpose)

            ## Open questions
            What should change after this attempt? The previous outcome is preserved until you edit the proposed spec.

            ## Next experiment
            Verify this observation in a second attempt and record what would count as success.
            """
        data.accounts[b.id]?.preview = Pair(
            report: report, spec: spec, parent: parent?.version ?? 0, revision: reflection.revision)
        notify("Local preview. Edit either document before saving.")
    }

    func previewOrCommit() {
        guard let block = research else { return }
        guard let pair = reflection.preview, pair.revision == reflection.revision else {
            reflect()
            return
        }
        guard pair.spec.nonempty != nil, pair.report.nonempty != nil else {
            error = "Both documents need content."
            return
        }
        let date = block.day
        let week = Day.weekID(date)
        let key = Day.monday(date)
        do {
            if let existing = data.editions.first(where: { $0.week == week && $0.blockID == block.id }) {
                finish(block)
                editionID = existing.id
                go(.history)
                return
            }
            if data.latest(date) == nil {
                try saveDirection(
                    date, direction: data.weeks[key]?.direction.nonempty ?? block.purpose.nonempty ?? block.title,
                    sources: data.weeks[key]?.sources ?? "")
            }
            let current = data.latest(date)?.version ?? 0
            guard pair.parent == current else {
                data.accounts[block.id]?.preview = nil
                reflect()
                notify("The weekly spec changed. Review the refreshed preview.")
                return
            }
            let item = Edition(
                week: week, blockID: block.id, title: block.title, completed: now, version: current + 1,
                parent: current,
                sources: (block.links ?? []) + [data.weeks[key]?.sources.nonempty].compactMap { $0 },
                input: reflection.text, report: pair.report, spec: pair.spec,
                publication: willPublishReport ? reportDestination : nil)
            try onCommit?(item)
            data.editions.append(item)
            PostHogSDK.shared.capture(
                "research_edition_saved",
                properties: ["version": item.version, "published_report": item.publication != nil])
            finish(block)
            editionID = item.id
            go(.history)
            if item.publication != nil {
                notify("Saved " + item.id + ". Report queued for " + data.preferences.projectLabel + ".")
            } else {
                notify("Saved " + item.id + " and completed the research block.")
            }
        } catch { self.error = error.localizedDescription }
    }

    func adjust() {
        guard let input = instructions.nonempty else { return }
        if data.preferences.assistant {
            prepare?("adjust")
            return
        }
        let phrase = input.lowercased()
        guard
            let b = focusedID.flatMap({ data.staged[$0] })
                ?? work.first(where: { $0.placement.kind == .suggested })
        else {
            notify("Select a block first, or choose an assistant in Settings.")
            return
        }
        if phrase.contains("smaller") || phrase.contains("split") {
            guard b.placement.kind == .suggested else {
                notify("Select an unplaced suggestion to split.")
                return
            }
            markEdit()
            data.drafts[b.id] = nil
            for title in ["Try one small example", "Check a second case"] {
                let c = Block(
                    type: .research, title: title, purpose: b.title, issueIDs: b.issueIDs,
                    question: b.question ?? b.purpose, sourceDate: b.day)
                data.drafts[c.id] = c
            }
        } else if phrase.contains("tomorrow") {
            place(b, .anytime(Day.plus(b.day, 1)))
        } else if phrase.contains("any time") {
            place(b, .anytime(b.day))
        } else {
            notify(
                "Local actions include “split”, “any time” and “tomorrow”. Choose an assistant for freeform adjustments."
            )
            return
        }
        instructions = ""
    }
    func proposeWeek() {
        if data.preferences.assistant {
            prepare?("prepareWeek")
            return
        }
        guard let goal = info.direction.nonempty ?? data.latest(selected)?.spec.nonempty else {
            notify("Set this week’s direction first.")
            return
        }
        let stages = [
            "Get a first version working", "Connect the pieces", "Verify the full flow", String(goal.prefix(120)),
        ]
        let checks = [
            "A single example runs.", "The parts work together.", "A second attempt succeeds.",
            "The intended user can try the result.",
        ]
        var last: String?
        markEdit()
        for i in 0..<4 {
            let date = Day.plus(week, i + 2)
            var d = data.day(date)
            if d.milestone.title.isEmpty { d.milestone.title = stages[i] }
            if d.milestone.integration?.nonempty == nil { d.milestone.integration = checks[i] }
            data.stageDay(d, weekly: true)
            let existing = data.tickets.values.filter { $0.milestoneDate == date }
            if !existing.isEmpty {
                last = existing.sorted { $0.id < $1.id }.last?.id
                continue
            }
            let issue = Issue(
                title: d.milestone.title, blockedBy: [last].compactMap { $0 }, milestoneDate: date,
                detail: checks[i])
            data.stageIssue(issue, daily: false)
            last = issue.id
        }
        reasoning = "Local starting outline. Edit milestones and blockers before confirming."
    }
}
