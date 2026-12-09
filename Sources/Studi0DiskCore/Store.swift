import Foundation
import Darwin

public final class DiskStore: @unchecked Sendable {
    public let base: URL
    public init(base: URL? = nil) throws {
        self.base = base ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Studi0Disk")
        try FileManager.default.createDirectory(at: self.base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for name in ["plans", "quarantine"] { try FileManager.default.createDirectory(at: self.base.appendingPathComponent(name), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
    }
    public func locked<T>(_ name: String = "operation", _ body: () throws -> T) throws -> T {
        let fd = open(base.appendingPathComponent(name + ".lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw DiskError.message("Cannot open operation lock.") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw DiskError.message("Another Studi0Disk operation is running. Try again when it finishes.") }
        defer { flock(fd, LOCK_UN) }
        return try body()
    }
    public func read<T: Decodable>(_ name: String, as: T.Type) throws -> T {
        try autoreleasepool {
            var data = try Data(contentsOf: base.appendingPathComponent(name))
            if name.hasSuffix(".lzfse") { data = try (data as NSData).decompressed(using: .lzfse) as Data }
            return try JSONDecoder().decode(T.self, from: data)
        }
    }
    public var snapshotURL: URL {
        let compressed = base.appendingPathComponent("scan.lzfse")
        return FileManager.default.fileExists(atPath: compressed.path) ? compressed : base.appendingPathComponent("scan.json")
    }
    public func loadScan() throws -> ScanSnapshot { try read(snapshotURL.lastPathComponent, as: ScanSnapshot.self) }
    public func loadScope(_ scope: StorageScope) throws -> ScanSnapshot { try read("scope-\(scope.rawValue).lzfse", as: ScanSnapshot.self) }
    public func activateScope(_ scope: StorageScope) throws { try activateSnapshot("scope-\(scope.rawValue).lzfse") }
    public func activateFolder(_ id: UUID) throws { try activateSnapshot("folder-\(id.uuidString).lzfse") }
    private func activateSnapshot(_ name: String) throws {
        try locked("snapshot") {
            try Data(contentsOf: base.appendingPathComponent(name)).write(to: base.appendingPathComponent("scan.lzfse"), options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: base.appendingPathComponent("scan.lzfse").path)
        }
    }
    public func write<T: Encodable>(_ value: T, to name: String) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let url = base.appendingPathComponent(name)
        var data = try encoder.encode(value)
        if name.hasSuffix(".lzfse") { data = try (data as NSData).compressed(using: .lzfse) as Data }
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func settings() throws -> Settings {
        if !FileManager.default.fileExists(atPath: base.appendingPathComponent("settings.json").path) { return Settings() }
        return try read("settings.json", as: Settings.self)
    }
    public func saveSettings(_ settings: Settings) throws { try locked("settings") { try write(settings, to: "settings.json") } }
    public func saveScan(_ scan: ScanSnapshot, scope: StorageScope? = nil) throws { try saveScan(scan, scope: scope, folderID: nil) }
    public func saveScan(_ scan: ScanSnapshot, scope: StorageScope?, folderID: UUID?) throws {
        try locked("snapshot") {
            try write(scan, to: "scan.lzfse")
            if let scope {
                let url = base.appendingPathComponent("scope-\(scope.rawValue).lzfse")
                try Data(contentsOf: base.appendingPathComponent("scan.lzfse")).write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
            if let folderID {
                let url = base.appendingPathComponent("folder-\(folderID.uuidString).lzfse")
                try Data(contentsOf: base.appendingPathComponent("scan.lzfse")).write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
            let legacy = base.appendingPathComponent("scan.json")
            if FileManager.default.fileExists(atPath: legacy.path) { try FileManager.default.removeItem(at: legacy) }
        }
    }
    public func savePlan(_ plan: CleanupPlan) throws { try write(plan, to: "plans/\(plan.id.uuidString).json") }
    public func plan(_ id: String) throws -> CleanupPlan {
        guard let uuid = UUID(uuidString: id) else { throw DiskError.message("Invalid plan ID.") }
        return try read("plans/\(uuid.uuidString).json", as: CleanupPlan.self)
    }
    public func audit(_ activity: Activity) throws {
        try locked("journal") {
            let url = base.appendingPathComponent("activity.jsonl")
            let fd = open(url.path, O_CREAT | O_WRONLY | O_APPEND | O_NOFOLLOW, 0o600)
            guard fd >= 0 else { throw DiskError.message("Cannot write audit log; cleanup stopped.") }
            defer { close(fd) }
            var data = try JSONEncoder().encode(activity); data.append(10)
            let written = data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, data.count) }
            guard written == data.count, fsync(fd) == 0 else { throw DiskError.message("Cannot persist audit log; cleanup stopped.") }
        }
    }
    public func activity() -> [Activity] {
        guard let data = try? Data(contentsOf: base.appendingPathComponent("activity.jsonl")), let string = String(data: data, encoding: .utf8) else { return [] }
        return string.split(separator: "\n").suffix(500).compactMap { try? JSONDecoder().decode(Activity.self, from: Data($0.utf8)) }.reversed()
    }
}

public struct QuarantineReceipt: Codable, Identifiable, Sendable {
    public var id: UUID
    public var date: Date
    public var original: String
    public var stored: String
    public var bytes: Int64
    public var inode: UInt64
    public var device: UInt64
    // Manually selected general files are never covered by build-cache expiry rules.
    public var manualItem: Bool? = nil
}
