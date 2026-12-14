import Foundation

/// Edges refer to their endpoints, so either path opens the same note.
enum ProjectPart: String, Codable, CaseIterable, Identifiable {
    case root, mind, product, people, realization, communication, experience
    var id: String { rawValue }
    var label: String {
        switch self {
        case .mind: "Idea / Mind"
        case .root: "Overview"
        default: rawValue.capitalized
        }
    }
    var icon: String {
        switch self {
        case .root: "triangle"
        case .mind: "lightbulb"
        case .product: "shippingbox"
        case .people: "person.2"
        case .realization: "checkmark.diamond"
        case .communication: "bubble.left.and.bubble.right"
        case .experience: "hand.tap"
        }
    }
    var endpoints: [ProjectPart] {
        switch self {
        case .realization: [.mind, .product]
        case .communication: [.mind, .people]
        case .experience: [.product, .people]
        default: []
        }
    }
    var related: [ProjectPart] {
        if self == .root { return [.realization, .communication, .experience] }
        return endpoints.isEmpty ? Self.allCases.filter { $0.endpoints.contains(self) } : endpoints
    }
    var question: String {
        switch self {
        case .root: "What would make this release worthwhile?"
        case .mind: "What should be different when this works?"
        case .product: "What can we reliably build and ship?"
        case .people: "Whose experience can we learn from?"
        case .realization: "Does the product do what we intended?"
        case .communication: "Did people understand what we meant?"
        case .experience: "What did people actually manage to do?"
        }
    }
    var hint: String {
        switch self {
        case .root: "Choose a corner or side to explore the project."
        case .mind: "Write down what counts as finished and which assumptions are still open."
        case .product: "Name the build and the cases you can reproduce."
        case .people: "Who can try it, and whose point of view is missing?"
        case .realization: "Compare one promised behavior with a test on a specific build."
        case .communication: "Compare the words you used with what someone said back."
        case .experience: "Describe the first action you saw, including any help or detours."
        }
    }
}

struct ProjectNote: Codable, Equatable {
    var finding = ""
    var detail = ""
}

struct CueProject: Identifiable, Codable, Equatable {
    var id = UUID().uuidString.lowercased()
    var name: String
    var intent = ""
    var objective = ""
    var cadenceDays = 7
    var firstDue: String
    var notes: [String: ProjectNote] = [:]
    var archived = false

    var cadence: String { cadenceDays == 14 ? "Every other week" : "Weekly" }
    static func saturday(_ today: String, cadence: Int = 7) -> String {
        Day.plus(today, (5 - Day.index(today) + 7) % 7 + cadence - 7)
    }
    func due(on today: String) -> String {
        guard today > firstDue, cadenceDays > 0 else { return firstDue }
        let days = Day.cal.dateComponents([.day], from: Day.date(firstDue), to: Day.date(today)).day ?? 0
        return Day.plus(firstDue, ((days + cadenceDays - 1) / cadenceDays) * cadenceDays)
    }
    func note(_ part: ProjectPart) -> ProjectNote { notes[part.id] ?? .init() }

    func mapLabel(_ part: ProjectPart) -> String {
        note(part).finding.nonempty ?? (part == .root ? objective.nonempty ?? "Set an objective" : "Unknown")
    }

    // This example is read-only. It never enters the user's portfolio.
    static let example = CueProject(
        id: "gleam-resume-example", name: "Gleam",
        intent: "Let coordinators finish visit work without managing the agent.",
        objective: "Finish two visits in chat after sign-in.", firstDue: "2026-12-19",
        notes: [
            "root": .init(
                finding: "People lose the next step after sign-in.",
                detail:
                    "Only one of three returning coordinators resumed without help. Watch the first click to separate a routing error from an unclear prompt."
            ),
            "mind": .init(
                finding: "Completion defined", detail: "Two approvals, two final job IDs, no pending actions."),
            "product": .init(
                finding: "4 of 6 routes",
                detail:
                    "On build 11 both reversed-order cases failed. The client used the most recently active visit."
            ),
            "people": .init(
                finding: "3 observed",
                detail: "Three returning coordinators familiar with Tasks. No first-time users."),
            "realization": .init(
                finding: "One order tested",
                detail:
                    "The standard order completed both visits on build 11. The reversed order was outside this run."
            ),
            "communication": .init(
                finding: "No retelling yet",
                detail:
                    "“After sign-in, continue your work in chat.” We have the message and no direct comprehension test."
            ),
            "experience": .init(
                finding: "1 of 3 unaided",
                detail:
                    "Session A · 00:42\nAfter returning, participant A opens Tasks and asks which visit is active.\n\nB asked for help. C resumed unaided. The reason for the detour is unknown."
            ),
        ])
}

struct Portfolio: Codable, Equatable {
    static let limit = 5
    var projects: [CueProject]
    var selectedID: String?
    var active: [CueProject] { projects.filter { !$0.archived } }
    var selected: CueProject? { active.first { $0.id == selectedID } ?? active.first }

    init(today: String) {
        projects = [CueProject(id: "gleam", name: "Gleam", firstDue: CueProject.saturday(today))]
        selectedID = "gleam"
    }
    mutating func save(_ input: CueProject) throws {
        var p = input
        p.name = p.name.clean
        guard (1...48).contains(p.name.count), !p.name.contains(where: \.isNewline),
            !projects.contains(where: {
                $0.id != p.id && $0.name.localizedCaseInsensitiveCompare(p.name) == .orderedSame
            })
        else { throw CueError("Use a unique project name of 1–48 characters.") }
        guard [7, 14].contains(p.cadenceDays), Day.parse(p.firstDue) != nil, p.id != CueProject.example.id else {
            throw CueError("Choose a weekly or two-week release date.")
        }
        guard p.archived || active.filter({ $0.id != p.id }).count < Self.limit else {
            throw CueError("Archive one of your five active projects first.")
        }
        if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i] = p } else { projects.append(p) }
        if !p.archived { selectedID = p.id } else if selectedID == p.id { selectedID = active.first?.id }
    }
}

extension Planner {
    var portfolio: Portfolio { data.portfolio ?? Portfolio(today: today) }
    func saveProject(_ project: CueProject) {
        do {
            var list = portfolio
            try list.save(project)
            data.portfolio = list
            sampleProject = false
            sheet = nil
        } catch { self.error = error.localizedDescription }
    }
    func newProject() {
        sheet = .project(CueProject(name: "", firstDue: CueProject.saturday(today)), nil)
    }
}
