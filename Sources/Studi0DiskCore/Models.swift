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
    // Missing in older rules: retain their original quarantine-only authorization.
    public var riskBasedCleanup: Bool? = nil
    public var intervalHours = 24
    public var minimumAgeDays = 14
    public var freeSpaceBelowGB: Double = 50
    public var candidateAboveGB: Double = 5
    public var maximumGB: Double = 20
    public var lastRun: Date?
    public init(name: String, root: String) { self.name = name; self.root = root; riskBasedCleanup = true }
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
    public var risk: CleanupRisk {
        switch kind {
        case "Swift build cache", "Xcode build cache": return .rebuildable
        case "Xcode derived data": return .review
        default: return .history
        }
    }
}
public enum CleanupDisposition: String, Codable, CaseIterable, Sendable {
    case skip, delete, quarantine
    public var title: String {
        switch self {
        case .skip: return "Leave in place"
        case .delete: return "Delete permanently"
        case .quarantine: return "Quarantine"
        }
    }
}
public enum CleanupRisk: String, Sendable {
    case rebuildable, review, history, personal, uncertain
    public var title: String {
        switch self {
        case .rebuildable: return "Rebuildable · lower risk"
        case .review: return "Your choice · review impact"
        case .history, .personal: return "Recovery recommended · higher risk"
        case .uncertain: return "Your choice · uncertain impact"
        }
    }
    public var impact: String {
        switch self {
        case .rebuildable: return "Verified old, untracked build output. The next build will regenerate it and may take longer or download dependencies. Permanent deletion cannot be undone here."
        case .review: return "Derived data can include build products, indexes and diagnostic logs. Builds and indexing can regenerate, but original logs may be lost. Choose what to do; it stays in place by default."
        case .personal: return "This may contain personal data, application state or original work that cannot be regenerated. Quarantine preserves a recovery option; moving it can still affect the apps that use it."
        case .uncertain: return "This may be disposable, but its owner and dependencies are not verified. Review the impact before choosing deletion or quarantine; it stays in place by default."
        case .history: return "Test results preserve the original run's diagnostics and attachments. Rerunning tests does not recreate that history. Keep a recovery copy in quarantine before deciding to remove it."
        }
    }
    public var recommended: CleanupDisposition {
        switch self { case .rebuildable: return .delete; case .review, .uncertain: return .skip; case .history, .personal: return .quarantine }
    }
    public var choices: [CleanupDisposition] {
        (self == .history || self == .personal) ? [.skip, .quarantine] : [.skip, .delete, .quarantine]
    }
}
public struct CleanupOutcome: Sendable {
    public var deleted = 0
    public var deletedBytes: Int64 = 0
    public var receipts: [QuarantineReceipt] = []
    public var skipped = 0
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
