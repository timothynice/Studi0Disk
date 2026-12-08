import Foundation

public struct DiskNode: Codable, Identifiable, Sendable {
    public var id: String { path }
    public var path: String
    public var name: String
    public var directory: Bool
    public var logical: Int64
    public var allocated: Int64
    public var modified: Date
    public var children: [DiskNode]
    public var files: Int
    public var newest: Date
    public var virtual: Bool? = nil
    public init(path: String, directory: Bool, logical: Int64 = 0, allocated: Int64 = 0, modified: Date = .distantPast, children: [DiskNode] = [], files: Int = 0, newest: Date? = nil) {
        self.path = path; name = (path as NSString).lastPathComponent
        self.directory = directory; self.logical = logical; self.allocated = allocated
        self.modified = modified; self.children = children; self.files = files; self.newest = newest ?? modified
    }
    public func find(_ path: String) -> DiskNode? {
        if self.path == path { return self }
        guard virtual == true || PathSafety.contains(path, in: self.path) else { return nil }
        for child in children { if let found = child.find(path) { return found } }
        return nil
    }
    public func parent(of path: String) -> DiskNode? {
        if children.contains(where: { $0.path == path }) { return self }
        guard virtual == true || PathSafety.contains(path, in: self.path) else { return nil }
        for child in children { if let parent = child.parent(of: path) { return parent } }
        return nil
    }
}
public struct ScanSnapshot: Codable, Sendable {
    public var id = UUID()
    public var date = Date()
    public var root: DiskNode
    public var warnings: [String]
    public var omitted: Int
    public var complete: Bool
    public var duration: Double
    public var detailDepth: Int? = nil
}
public struct CleanupRule: Codable, Identifiable, Sendable, Equatable {
    public var id = UUID()
    public var name: String
    public var root: String
    public var enabled = false
    public var automatic = false
    public var intervalHours = 24
    public var minimumAgeDays = 14
    public var freeSpaceBelowGB: Double = 50
    public var candidateAboveGB: Double = 5
    public var maximumGB: Double = 20
    public var lastRun: Date?
    public init(name: String, root: String) { self.name = name; self.root = root }
}
public struct Settings: Codable, Sendable {
    public var rules: [CleanupRule] = []
    public var paused = true
    public var expiryEnabled = false
    public var quarantineDays = 14
    public var expiryMaximumGB: Double = 20
    public init() {}
}
public struct Candidate: Codable, Identifiable, Sendable {
    public var id: String { path }
    public var path: String
    public var project: String
    public var kind: String
    public var bytes: Int64
    public var newest: Date
    public var inode: UInt64
    public var device: UInt64
}
public struct CleanupPlan: Codable, Identifiable, Sendable {
    public var id = UUID()
    public var created = Date()
    public var root: String
    public var ageDays: Int
    public var candidates: [Candidate]
    public var notes: [String]
    public var bytes: Int64 { candidates.reduce(0) { $0 + $1.bytes } }
}
public struct Activity: Codable, Identifiable, Sendable {
    public var id = UUID()
    public var date = Date()
    public var kind: String
    public var message: String
    public var paths: [String]
    public var bytes: Int64
    public var freeBefore: Int64?
    public var freeAfter: Int64?
    public init(_ kind: String, _ message: String, paths: [String] = [], bytes: Int64 = 0, freeBefore: Int64? = nil, freeAfter: Int64? = nil) {
        self.kind = kind; self.message = message; self.paths = paths; self.bytes = bytes; self.freeBefore = freeBefore; self.freeAfter = freeAfter
    }
}
public enum DiskError: LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let s) = self { return s }; return nil }
}
public enum PathSafety {
    public static func canonical(_ path: String) -> String { URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.resolvingSymlinksInPath().path }
    public static func contains(_ path: String, in root: String) -> Bool { path == root || path.hasPrefix(root == "/" ? "/" : root + "/") }
    public static func safeRoot(_ path: String) throws -> String {
        let root = canonical(path)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard root != "/", root != home, contains(root, in: home), !contains(root, in: home + "/.Trash"), !contains(root, in: home + "/Library"), !contains(root, in: home + "/.codex"), !contains(root, in: home + "/.ssh") else {
            throw DiskError.message("Cleanup scope must be a specific folder inside your home, outside Library, Trash, and agent settings.")
        }
        guard (try URL(fileURLWithPath: root).resourceValues(forKeys: [.isDirectoryKey])).isDirectory == true else { throw DiskError.message("Choose an existing directory.") }
        return root
    }
}
public func formatBytes(_ value: Int64) -> String { ByteCountFormatter.string(fromByteCount: value, countStyle: .file) }
public func freeBytes(at path: String) -> Int64 {
    ((try? FileManager.default.attributesOfFileSystem(forPath: path)[.systemFreeSize]) as? NSNumber)?.int64Value ?? 0
}
