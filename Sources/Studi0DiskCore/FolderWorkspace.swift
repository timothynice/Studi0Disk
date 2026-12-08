import Foundation

/// Persistent navigation and read-only scan preferences; never cleanup authorization.
public struct FolderWorkspace: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var path: String
    public var watchMinutes: Int
    public var lastChecked: Date?
    public init(id: UUID = UUID(), name: String? = nil, path: String, watchMinutes: Int = 0) {
        self.id = id; self.path = PathSafety.canonical(path)
        self.name = name ?? URL(fileURLWithPath: self.path).lastPathComponent
        self.watchMinutes = watchMinutes; self.lastChecked = nil
    }
    public func isDue(at date: Date) -> Bool {
        watchMinutes > 0 && date.timeIntervalSince(lastChecked ?? .distantPast) >= Double(watchMinutes) * 60
    }
    public var snapshotName: String { "folder-\(id.uuidString).lzfse" }
}
