import Foundation
import simd

struct Hue: Equatable {
    var a, b, c, accent: SIMD3<Float>
    var intensity: Float
    static let blue = Hue(
        a: [31, 92, 255], b: [89, 217, 255], c: [148, 102, 255], accent: [61, 123, 255], intensity: 0.55)
    static let yellow = Hue(
        a: [255, 186, 40], b: [255, 232, 120], c: [255, 150, 60], accent: [245, 197, 66], intensity: 0.8)
    static let orange = Hue(
        a: [255, 110, 30], b: [255, 170, 80], c: [255, 70, 90], accent: [255, 138, 61], intensity: 1)
    static let red = Hue(
        a: [255, 40, 60], b: [255, 110, 90], c: [210, 30, 120], accent: [255, 59, 71], intensity: 1.15)
    func mix(_ other: Hue, _ t: Float) -> Hue {
        Hue(
            a: a + (other.a - a) * t, b: b + (other.b - b) * t, c: c + (other.c - c) * t,
            accent: accent + (other.accent - accent) * t, intensity: intensity + (other.intensity - intensity) * t)
    }
    static func elapsed(_ fraction: Double) -> Hue {
        switch fraction {
        case ..<0.45: return .blue
        case ..<0.50: return blue.mix(.yellow, Float((fraction - 0.45) / 0.05))
        case ..<0.78: return .yellow
        case ..<0.80: return yellow.mix(.orange, Float((fraction - 0.78) / 0.02))
        case ..<1: return .orange
        default: return .red
        }
    }
}

struct Moment: Equatable {
    enum Mode { case active, between, tomorrow, empty }
    var mode: Mode
    var block: Block
    var next: [Block]
    var now: Date
    var fraction: Double {
        guard let i = block.placement.interval else { return 0 }
        return now.timeIntervalSince(i.start) / i.duration
    }
    var glowing: Bool { mode == .active }
    var status: String {
        switch mode {
        case .active:
            let diff = block.end.timeIntervalSince(now) / 60
            let due = Day.time(block.end)
            if diff <= 0 { return "Overdue \(Int((-diff).rounded(.down))) min  ·  was due \(due)" }
            return "Due \(due)  ·  \(Int(ceil(diff))) min left"
        case .between:
            return "Starts \(Day.time(block.start))  ·  in \(Int(ceil(block.start.timeIntervalSince(now)/60))) min"
        case .tomorrow:
            return "Tomorrow  ·  \(Day.time(block.start))"
        case .empty: return "No more blocks today"
        }
    }

    static func resolve(_ state: Workspace, at now: Date) -> Moment {
        let today = Day.key(now)
        let pending = state.blocks.values.filter {
            !$0.isDone && $0.placement.interval != nil && ($0.day == today || ($0.start <= now && $0.end > now))
        }
        var all = Array(pending)
        if let m = state.morning(today) { all.append(m) }
        all.sort(by: Workspace.byTime)
        let started = all.filter { $0.start <= now }
        // A later block takes over at its start, even if the previous block is still open.
        let last = all.last { $0.start <= now }
        let takenOver = state.blocks.values.contains { b in
            b.day == today && b.placement.kind == .timed && b.start <= now
                && b.start > (last?.start ?? .distantFuture) && b.isDone
        }
        if let chosen = started.first(where: \.isMorning) ?? (takenOver ? nil : last) {
            let next = all.filter { $0.id != chosen.id && ($0.start > now || $0.end > now) }
            return .init(mode: .active, block: chosen, next: Array(next.prefix(2)), now: now)
        }
        let future = all.filter { $0.start > now }
        if let first = future.first {
            return .init(mode: .between, block: first, next: Array(future.dropFirst().prefix(2)), now: now)
        }
        let tomorrow = Day.plus(today, 1)
        var later = state.work(tomorrow, staged: false).filter { !$0.isDone && $0.placement.interval != nil }
        if let m = state.morning(tomorrow) { later.append(m) }
        later.sort(by: Workspace.byTime)
        var empty = Block.morning(tomorrow)
        empty.title = "Plan tomorrow"
        empty.purpose = "Choose work for your next day."
        return .init(
            mode: later.isEmpty ? .empty : .tomorrow,
            block: later.first ?? empty, next: Array(later.dropFirst().prefix(2)), now: now)
    }
}

#if DEBUG
    enum Fixtures {
        static let friday = "2026-12-18"
        static func example(type: WorkType = .research, elapsed: Int = 78) -> (Workspace, Date) {
            let f = friday
            var w = Workspace()
            w.acknowledged = true
            w.weeks[Day.monday(f)] = .init(
                direction: "Let guests change an RSVP.", sources: "Test the returning guest flow.")
            let save = Issue(
                id: "RSVP-14", key: "RSVP-14", title: "Persist the edited count", status: "In progress",
                url: "https://linear.app", milestoneDate: f)
            let restore = Issue(
                id: "RSVP-18", key: "RSVP-18", title: "Show the returning guest view", blockedBy: [save.id],
                milestoneDate: f)
            w.issues = [save.id: save, restore.id: restore]
            w.days[f] = DayPlan(
                date: f, types: [.execution], milestone: .init(title: "Reopen and see the change"),
                selected: [save.id, restore.id])
            var b = Block(
                type: type, title: "Try the guest link",
                purpose: "Research day  ·  Explore ideas around guest RSVPs",
                placement: .timed(Day.at(f, 11)),
                question: "Can a guest reopen the invite on a second device and still see their RSVP?")
            if type == .execution {
                b.title = "Fix the save request"
                b.purpose = "Friday milestone  ·  Reopen and see the change"
                b.issueIDs = [save.id, restore.id]
            }
            if type != .planning {
                w.blocks[b.id] = b
                w.morningDone.insert(f)
            }
            for (t, h) in [("Restore the saved count", 14), ("Test the whole flow", 16)] {
                let x = Block(
                    type: .execution, title: t, purpose: "Check the RSVP on a new device.",
                    issueIDs: [restore.id], placement: .timed(Day.at(f, h)))
                w.blocks[x.id] = x
            }
            w.busy = [
                Busy(title: "Design review", placement: .timed(Day.at(f, 10))),
                Busy(title: "Lunch", placement: .timed(Day.at(f, 12))),
            ]
            let data = try! JSON.encode(w)
            return (
                try! JSON.decode(Workspace.self, data),
                Day.at(f, type == .planning ? 9 : 11).addingTimeInterval(Double(elapsed) * 60)
            )
        }
    }
#endif
