import Foundation

/// Only the main workspace has the original database path and Keychain names.
/// User-entered labels never become paths or credential keys.
struct WorkspaceProfile: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    static let main = WorkspaceProfile(id: "main", name: "Personal")
    static func create(_ label: String, among profiles: [Self]) throws -> Self {
        let name = label.clean
        guard !name.isEmpty, name.count <= 48, !name.contains(where: { $0.isNewline }),
            !profiles.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame })
        else {
            throw CueError("Use a unique workspace name of 1–48 characters.")
        }
        return Self(id: UUID().uuidString.lowercased(), name: name)
    }
    var location: URL? {
        guard id != Self.main.id else { return nil }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/Cue Workspaces", isDirectory: true
        )
        .appendingPathComponent(id, isDirectory: true)
    }
    var namespace: String { id == Self.main.id ? "" : id + "." }
    var calendarName: String { id == Self.main.id ? "Cue" : "Cue · " + name }
    static var all: [Self] {
        guard let data = UserDefaults.standard.data(forKey: "CueWorkspaces"),
            let profiles = try? JSON.decode([Self].self, data)
        else { return [.main] }
        return [.main] + profiles.filter { UUID(uuidString: $0.id) != nil }
    }
    static var active: Self {
        let id = UserDefaults.standard.string(forKey: "CueActiveWorkspace")
        return all.first(where: { $0.id == id }) ?? .main
    }
    func activate() throws {
        var profiles = Self.all
        if !profiles.contains(self) { profiles.append(self) }
        let data = try JSON.encode(profiles.filter { $0.id != Self.main.id })
        UserDefaults.standard.set(data, forKey: "CueWorkspaces")
        UserDefaults.standard.set(id, forKey: "CueActiveWorkspace")
    }
}
