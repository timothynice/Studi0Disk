import Foundation

public enum StorageScope: String, Codable, CaseIterable, Sendable {
    case fullDisk, development, ai, custom
    public var title: String { switch self { case .fullDisk: "Full disk"; case .development: "Development"; case .ai: "AI storage"; case .custom: "Folder" } }
    public var symbol: String { switch self { case .fullDisk: "internaldrive"; case .development: "folder"; case .ai: "sparkles.rectangle.stack"; case .custom: "folder.badge.plus" } }
}
public struct WorkspacePreferences: Codable, Sendable {
    public var developmentFolder = NSHomeDirectory() + "/Development"
    public init() {}
}
public struct VolumeUsage: Sendable {
    public var total: Int64
    public var free: Int64
    public var used: Int64 { max(0, total - free) }
    public var fraction: Double { total > 0 ? min(1, max(0, Double(used) / Double(total))) : 0 }
    public init(at path: String = NSHomeDirectory()) {
        let info = (try? FileManager.default.attributesOfFileSystem(forPath: path)) ?? [:]
        total = (info[.systemSize] as? NSNumber)?.int64Value ?? 0
        free = (info[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    }
}
public enum StorageScanning {
    public static var dataRoot: String { FileManager.default.fileExists(atPath: "/System/Volumes/Data/Users") ? "/System/Volumes/Data" : "/" }
    public static func fullDisk(using scanner: DiskScanner, progress: (@Sendable (Int, String) -> Void)? = nil) throws -> ScanSnapshot {
        try fullDisk(using: scanner, partial: nil, progress: progress)
    }
    public static func fullDisk(using scanner: DiskScanner, partial: (@Sendable (ScanSnapshot) -> Void)?, progress: (@Sendable (Int, String) -> Void)? = nil) throws -> ScanSnapshot {
        // The writable startup volume contains user files, apps, and caches. macOS's
        // sealed system volume and APFS snapshots are represented by capacity totals,
        // never misrepresented as enumerated files. Firmlinks get normal /Users paths.
        var result = try scanner.scan(dataRoot, storedDepth: 6, presentationRoot: "/", partial: { snapshot in
            var preview = snapshot; preview.root.name = "Macintosh HD · Data"; partial?(preview)
        }, progress: progress)
        result.root.name = "Macintosh HD · Data"
        return result
    }
}
public struct AIStorageLocation: Sendable {
    public let tool: String
    public let label: String
    public let relativePath: String
    public var path: String { NSHomeDirectory() + "/" + relativePath }
}
public enum AIStorage {
    // Disjoint roots: categories are the actual children, never double-counted
    // with their parent. Nothing here reads message content or auth files.
    public static let locations: [AIStorageLocation] = [
        .init(tool: "Codex", label: "CLI & agent data", relativePath: ".codex"),
        .init(tool: "Codex", label: "Desktop data", relativePath: "Library/Application Support/Codex"),
        .init(tool: "Codex", label: "Desktop cache", relativePath: "Library/Caches/com.openai.codex"),
        .init(tool: "Claude", label: "Claude Code", relativePath: ".claude"),
        .init(tool: "Claude", label: "Desktop data", relativePath: "Library/Application Support/Claude"),
        .init(tool: "Claude", label: "Desktop cache", relativePath: "Library/Caches/com.anthropic.claudefordesktop"),
        .init(tool: "Ollama", label: "Models & configuration", relativePath: ".ollama"),
        .init(tool: "Hugging Face", label: "Downloaded models", relativePath: ".cache/huggingface"),
        .init(tool: "LM Studio", label: "Local models", relativePath: ".lmstudio/models"),
        .init(tool: "LM Studio", label: "Legacy models", relativePath: ".cache/lm-studio/models")
    ]
    public static func scan(using scanner: DiskScanner, home: String = NSHomeDirectory(), progress: (@Sendable (Int, String) -> Void)? = nil) throws -> ScanSnapshot {
        let start = Date()
        var tools: [String: [DiskNode]] = [:], warnings: [String] = [], omitted = 0, complete = true, visited = 0
        for location in locations {
            let path = home + "/" + location.relativePath
            guard FileManager.default.fileExists(atPath: path) else { continue }
            guard PathSafety.canonical(path) == URL(fileURLWithPath: PathSafety.canonical(home)).appendingPathComponent(location.relativePath).standardizedFileURL.path else {
                omitted += 1; warnings.append("Linked AI storage omitted: " + path); continue
            }
            let offset = visited
            // Compact metadata, with all underlying bytes still counted.
            let snapshot = try scanner.scan(path, storedDepth: 4) { count, path in progress?(offset + count, path) }
            visited += snapshot.root.files
            var node = snapshot.root; node.name = location.label
            tools[location.tool, default: []].append(node)
            warnings += snapshot.warnings; omitted += snapshot.omitted; complete = complete && snapshot.complete
        }
        var children: [DiskNode] = []
        for (tool, roots) in tools {
            var group = aggregate(path: home + "/@studi0disk/" + tool, name: tool, children: roots)
            group.virtual = true; children.append(group)
        }
        var root = aggregate(path: home + "/@studi0disk/ai", name: "AI storage", children: children)
        root.virtual = true
        return ScanSnapshot(root: root, warnings: Array(warnings.prefix(100)), omitted: omitted, complete: complete, duration: Date().timeIntervalSince(start), detailDepth: 4)
    }
    private static func aggregate(path: String, name: String, children: [DiskNode]) -> DiskNode {
        var node = DiskNode(path: path, directory: true, logical: children.reduce(0) { $0 + $1.logical }, allocated: children.reduce(0) { $0 + $1.allocated }, children: children.sorted { $0.allocated > $1.allocated }, files: children.reduce(0) { $0 + $1.files })
        node.name = name; return node
    }
    public static func tool(for path: String) -> String? {
        if path.contains("/@studi0disk/") { return locations.map(\.tool).first { path.hasSuffix("/" + $0) } }
        return locations.first { PathSafety.contains(path, in: $0.path) }?.tool
    }
    public static func category(_ node: DiskNode) -> String {
        switch node.name.lowercased() {
        case "sessions", "archived_sessions", "projects", "history.jsonl", "history": return "Conversation history · preserve unless explicitly reviewed"
        case "worktrees", "workspaces", "file-history": return "Worktree or recovery data · may contain unsaved work"
        case "models", "blobs", "hub": return "Downloaded models · manage in the owning tool"
        case "cache", "caches", "code cache", "gpucache", "logs", "log": return "Cache or diagnostics · review with the owning tool"
        case "auth.json", "config.toml", "settings.json", "credentials", "plugins", "skills": return "Settings, credentials, or extensions · protected"
        default: return "Tool-managed data · size alone does not imply safe cleanup"
        }
    }
}

// Geometry is independent of drawing so both charts share exactly the same totals.
public struct OrbitSector: Sendable {
    public let path: String
    public let name: String
    public let start: Double
    public let end: Double
    public let depth: Int
    public let bytes: Int64
    public let colorPath: String
}
public enum StorageCharts {
    public static func bytes(_ node: DiskNode, allocated: Bool) -> Int64 { max(0, allocated ? node.allocated : node.logical) }
    public static func ranked(_ root: DiskNode, allocated: Bool) -> [DiskNode] {
        root.children.filter { bytes($0, allocated: allocated) > 0 }.sorted { bytes($0, allocated: allocated) == bytes($1, allocated: allocated) ? $0.path < $1.path : bytes($0, allocated: allocated) > bytes($1, allocated: allocated) }
    }
    public static func orbit(_ root: DiskNode, allocated: Bool, depthLimit: Int = 4) -> [OrbitSector] {
        var result: [OrbitSector] = []
        func walk(_ parent: DiskNode, start: Double, end: Double, depth: Int, color: String?) {
            guard depth <= depthLimit else { return }
            let total = Double(bytes(parent, allocated: allocated)); guard total > 0 else { return }
            var cursor = start
            for node in ranked(parent, allocated: allocated) {
                let angle = min(end - cursor, (end - start) * Double(bytes(node, allocated: allocated)) / total)
                let next = cursor + angle
                if angle > 0.001 {
                    result.append(OrbitSector(path: node.path, name: node.name, start: cursor, end: next, depth: depth, bytes: bytes(node, allocated: allocated), colorPath: color ?? node.path))
                    walk(node, start: cursor, end: next, depth: depth + 1, color: color ?? node.path)
                }
                cursor = next
            }
        }
        walk(root, start: 0, end: .pi * 2, depth: 1, color: nil)
        return result
    }
}
