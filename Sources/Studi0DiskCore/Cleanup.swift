import Foundation
import Darwin

public enum Command {
    public static func run(_ executable: String, _ arguments: [String]) throws -> (Int32, String) {
        try run(executable, arguments, captureError: false)
    }
    public static func run(_ executable: String, _ arguments: [String], captureError: Bool) throws -> (Int32, String) {
        let process = Process(); process.executableURL = URL(fileURLWithPath: executable); process.arguments = arguments
        let pipe = Pipe(); process.standardOutput = pipe; process.standardError = FileHandle.nullDevice
        if captureError { process.standardError = pipe }
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile(); process.waitUntilExit()
        return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
    public static func buildIsActive() throws -> Bool {
        let (status, output) = try run("/bin/ps", ["-axo", "comm="])
        guard status == 0 else { throw DiskError.message("Cannot verify active builds.") }
        let names: Set<String> = ["xcodebuild", "swift-build", "swift-frontend", "clang", "clang++", "ninja", "make", "cmake", "ld"]
        return output.split(separator: "\n").contains { names.contains(URL(fileURLWithPath: String($0).trimmingCharacters(in: .whitespaces)).lastPathComponent) }
    }
}
public final class CleanupEngine {
    public let store: DiskStore
    private let buildIsActive: () throws -> Bool
    private let openFiles: (String) throws -> Int32
    public init(store: DiskStore, buildIsActive: @escaping () throws -> Bool = Command.buildIsActive, openFiles: @escaping (String) throws -> Int32 = { try Command.run("/usr/sbin/lsof", ["-t", "+D", $0]).0 }) { self.store = store; self.buildIsActive = buildIsActive; self.openFiles = openFiles }
    private func projectFor(_ path: String, scope: String) -> String? {
        var url = URL(fileURLWithPath: path).deletingLastPathComponent()
        while PathSafety.contains(url.path, in: scope) {
            // Git worktrees (.git files) are supported too.
            if FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path) { return url.path }
            if url.path == scope { break }; url.deleteLastPathComponent()
        }
        return nil
    }
    private func kind(_ path: String, project: String) -> String? {
        let fm = FileManager.default, url = URL(fileURLWithPath: path), name = url.lastPathComponent
        let relative = String(path.dropFirst(project.count + 1))
        if name == ".build", url.deletingLastPathComponent().path == project,
           fm.fileExists(atPath: project + "/Package.swift"), fm.fileExists(atPath: path + "/workspace-state.json") { return "Swift build cache" }
        if name.hasPrefix("DerivedData"), (relative == name || relative == ".codex-dev/" + name),
           fm.fileExists(atPath: path + "/Build"), fm.fileExists(atPath: path + "/info.plist") { return "Xcode derived data" }
        if name.hasSuffix(".xcresult"), relative.hasPrefix(".codex-dev/") { return "Xcode test result" }
        if relative == "build", fm.fileExists(atPath: path + "/info.plist") {
            let hasXcode = ((try? fm.contentsOfDirectory(atPath: project)) ?? []).contains { $0.hasSuffix(".xcodeproj") || $0.hasSuffix(".xcworkspace") }
            if hasXcode { return "Xcode build cache" }
        }
        return nil
    }
    private func candidate(_ path: String, root: String, cutoff: Date) throws -> Candidate? {
        guard PathSafety.canonical(path) == path, PathSafety.contains(path, in: root), path != root,
              let project = projectFor(path, scope: root), let category = kind(path, project: project) else { return nil }
        var st = stat()
        guard lstat(path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR else { return nil }
        let relative = String(path.dropFirst(project.count + 1))
        let (gitStatus, tracked) = try Command.run("/usr/bin/git", ["--literal-pathspecs", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-C", project, "ls-files", "-z", "--", relative])
        guard gitStatus == 0, tracked.isEmpty else { return nil }
        // A complete, fresh traversal verifies age and identity. No symlinks, release artifacts, or unreadable trees.
        let scan = try DiskScanner().scan(path)
        guard scan.complete, scan.omitted == 0, scan.warnings.isEmpty, scan.root.newest < cutoff else { return nil }
        func protected(_ node: DiskNode) -> Bool {
            let n = node.name.lowercased()
            return n == ".git" || n.hasSuffix(".xcarchive") || n.hasSuffix(".dmg") || n.hasSuffix(".ipa") || n.hasSuffix(".p8") || node.children.contains(where: protected)
        }
        guard !protected(scan.root) else { return nil }
        return Candidate(path: path, project: project, kind: category, bytes: scan.root.allocated, newest: scan.root.newest, inode: UInt64(st.st_ino), device: UInt64(st.st_dev))
    }
    public func preview(root path: String, ageDays: Int = 14) throws -> CleanupPlan {
        let root = try PathSafety.safeRoot(path)
        guard ageDays >= 7, ageDays <= 3650 else { throw DiskError.message("Keep at least 7 days of recent build data.") }
        var result: [Candidate] = [], notes: [String] = []
        let cutoff = Date().addingTimeInterval(-Double(ageDays) * 86400)
        let excluded: Set<String> = [".git", "node_modules", ".venv", "venv", "Pods", "Carthage", ".Trash"]
        var directories = 0
        func walk(_ dir: URL, depth: Int) throws {
            guard depth < 8 else { notes.append("Search depth limit reached: \(dir.path)"); return }
            directories += 1
            guard directories < 20_000 else { throw DiskError.message("Cleanup scope contains too many directories. Choose a smaller project folder.") }
            let children: [URL]
            do { children = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) }
            catch { notes.append("Could not read \(dir.path)"); return }
            for url in children.sorted(by: { $0.path < $1.path }) {
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
                let name = url.lastPathComponent
                if excluded.contains(name) || name.hasSuffix(".xcarchive") || name.hasSuffix(".app") || name.hasSuffix(".bundle") { continue }
                if name == ".build" || name == "build" || name.hasPrefix("DerivedData") || name.hasSuffix(".xcresult") {
                    if let item = try candidate(url.path, root: root, cutoff: cutoff) { result.append(item) }
                    continue
                }
                try walk(url, depth: depth + 1)
            }
        }
        try walk(URL(fileURLWithPath: root), depth: 0)
        notes.append("Only verified untracked build caches and test results in Git projects are eligible. Recent, linked, protected, and ambiguous trees are excluded.")
        let plan = CleanupPlan(root: root, ageDays: ageDays, candidates: result, notes: notes)
        try store.savePlan(plan)
        try store.audit(Activity("preview", "Found \(result.count) candidates in \(root)", paths: result.map(\.path), bytes: plan.bytes))
        return plan
    }
    // Called only from the app's explicit review action or a locally enabled automatic rule.
    public func quarantine(_ plan: CleanupPlan, maximumBytes: Int64, authorizedRule: CleanupRule? = nil) throws -> [QuarantineReceipt] {
        try store.locked {
            guard Date().timeIntervalSince(plan.created) < 3600 else { throw DiskError.message("This preview expired. Preview again before cleanup.") }
            let root = try PathSafety.safeRoot(plan.root)
            try checkAuthorization(authorizedRule)
            guard plan.ageDays >= 7, plan.bytes <= maximumBytes, maximumBytes > 0 else { throw DiskError.message("Plan exceeds the cleanup safety limit.") }
            guard try !buildIsActive() else { throw DiskError.message("A build tool is active. Cleanup was deferred.") }
            let free = freeBytes(at: root)
            var receipts: [QuarantineReceipt] = []
            let cutoff = Date().addingTimeInterval(-Double(plan.ageDays) * 86400)
            for item in plan.candidates {
                try checkAuthorization(authorizedRule)
                guard let fresh = try candidate(item.path, root: root, cutoff: cutoff), fresh.inode == item.inode, fresh.device == item.device, fresh.newest == item.newest, fresh.bytes == item.bytes else {
                    try store.audit(Activity("skipped", "Candidate changed or no longer passes safety checks.", paths: [item.path])); continue
                }
                let openStatus = try openFiles(item.path)
                guard openStatus == 1 else { try store.audit(Activity("skipped", "Open files detected or open-file check unavailable.", paths: [item.path])); continue }
                guard try !buildIsActive() else { throw DiskError.message("A build started. Remaining cleanup deferred.") }
                let id = UUID(), directory = store.base.appendingPathComponent("quarantine/\(id.uuidString)")
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                let destination = directory.appendingPathComponent(URL(fileURLWithPath: item.path).lastPathComponent)
                var targetStat = stat(); guard stat(directory.path, &targetStat) == 0, UInt64(targetStat.st_dev) == item.device else { throw DiskError.message("Quarantine must be on the same volume; move was refused.") }
                let receipt = QuarantineReceipt(id: id, date: Date(), original: item.path, stored: destination.path, bytes: item.bytes, inode: item.inode, device: item.device)
                try store.write(receipt, to: "quarantine/\(id.uuidString)/receipt.json")
                try store.audit(Activity("intent", "Moving verified cache to recoverable quarantine.", paths: [item.path, destination.path], bytes: item.bytes))
                try checkAuthorization(authorizedRule)
                // Atomic rename: never recursively copy or delete a source tree.
                guard rename(item.path, destination.path) == 0 else { throw DiskError.message("Cannot quarantine \(item.path): \(String(cString: strerror(errno)))") }
                receipts.append(receipt)
                try store.audit(Activity("quarantined", "Cache quarantined. Storage is reclaimed only after moving it to Trash and emptying Trash.", paths: [item.path, destination.path], bytes: item.bytes, freeBefore: free, freeAfter: freeBytes(at: root)))
            }
            return receipts
        }
    }
    public func receipts() -> [QuarantineReceipt] {
        let root = store.base.appendingPathComponent("quarantine")
        return ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).compactMap { url in
            guard let item = try? JSONDecoder().decode(QuarantineReceipt.self, from: Data(contentsOf: url.appendingPathComponent("receipt.json"))), FileManager.default.fileExists(atPath: item.stored) else { return nil }; return item
        }.sorted { $0.date > $1.date }
    }
    public func restore(_ receipt: QuarantineReceipt) throws {
        try store.locked {
            let saved = try store.read("quarantine/\(receipt.id.uuidString)/receipt.json", as: QuarantineReceipt.self)
            guard saved.original == receipt.original, saved.stored == receipt.stored, PathSafety.contains(saved.stored, in: store.base.appendingPathComponent("quarantine").path), PathSafety.canonical(saved.stored) == saved.stored,
                  PathSafety.canonical(saved.original) == saved.original, !FileManager.default.fileExists(atPath: saved.original), FileManager.default.fileExists(atPath: URL(fileURLWithPath: saved.original).deletingLastPathComponent().path) else { throw DiskError.message("Restore refused: destination exists or a path changed.") }
            try store.audit(Activity("restore intent", "Restoring quarantined cache.", paths: [saved.original]))
            // moveItem refuses an existing destination, preserving a newly regenerated cache.
            try FileManager.default.moveItem(atPath: saved.stored, toPath: saved.original)
            try store.audit(Activity("restored", "Restored cache to its original location.", paths: [saved.original], bytes: saved.bytes))
        }
    }
    private func checkAuthorization(_ rule: CleanupRule?) throws {
        guard let rule else { return }
        let current = try store.settings()
        guard !current.paused, rule.enabled, rule.automatic, current.rules.contains(rule) else { throw DiskError.message("Rule authorization changed or automation paused. Remaining work stopped.") }
    }
    public func expireQuarantine() throws {
        try store.locked {
            let settings = try store.settings()
            guard !settings.paused, settings.expiryEnabled else { return }
            guard settings.quarantineDays >= 7, settings.quarantineDays <= 365,
                  settings.expiryMaximumGB.isFinite, settings.expiryMaximumGB > 0, settings.expiryMaximumGB <= 1000 else { throw DiskError.message("Invalid expiry limits.") }
            guard try !buildIsActive() else { throw DiskError.message("Active build detected; expiry deferred.") }
            let cutoff = Date().addingTimeInterval(-Double(settings.quarantineDays) * 86400)
            var expired: Int64 = 0
            for receipt in receipts() where receipt.date < cutoff {
                let current = try store.settings()
                guard !current.paused, current.expiryEnabled, current.quarantineDays == settings.quarantineDays, current.expiryMaximumGB == settings.expiryMaximumGB else { throw DiskError.message("Expiry authorization changed. Remaining expiry stopped.") }
                guard receipt.bytes >= 0, receipt.bytes <= Int64(settings.expiryMaximumGB * 1_000_000_000) - expired else { try store.audit(Activity("expiry skipped", "Item exceeds the remaining expiry size limit.", paths: [receipt.stored], bytes: receipt.bytes)); continue }
                let expected = store.base.appendingPathComponent("quarantine/\(receipt.id.uuidString)").appendingPathComponent(URL(fileURLWithPath: receipt.original).lastPathComponent).path
                guard receipt.stored == expected, PathSafety.canonical(expected) == expected else { throw DiskError.message("Quarantine path changed; expiry stopped.") }
                var st = stat()
                guard lstat(expected, &st) == 0, UInt64(st.st_ino) == receipt.inode, UInt64(st.st_dev) == receipt.device, st.st_mode & S_IFMT == S_IFDIR else { try store.audit(Activity("expiry skipped", "Quarantine directory identity changed.", paths: [expected])); continue }
                let scan = try DiskScanner().scan(expected)
                func protected(_ n: DiskNode) -> Bool {
                    let name = n.name.lowercased()
                    return name == ".git" || [".xcarchive", ".dmg", ".ipa", ".p8"].contains(where: name.hasSuffix) || n.children.contains(where: protected)
                }
                guard scan.complete, scan.omitted == 0, scan.warnings.isEmpty, scan.root.newest <= receipt.date, scan.root.allocated == receipt.bytes, !protected(scan.root) else {
                    try store.audit(Activity("expiry skipped", "Quarantined tree changed or could not be fully verified.", paths: [expected])); continue
                }
                let openStatus = try openFiles(expected)
                guard openStatus == 1, try !buildIsActive() else { try store.audit(Activity("expiry skipped", "Open files, active build, or unavailable open-file check.", paths: [expected])); continue }
                let latest = try store.settings()
                guard !latest.paused, latest.expiryEnabled, latest.quarantineDays == settings.quarantineDays else { throw DiskError.message("Expiry paused or changed.") }
                let free = freeBytes(at: store.base.path)
                try store.audit(Activity("expiry intent", "Permanently removing expired quarantine under local expiry authorization.", paths: [expected], bytes: receipt.bytes))
                try FileManager.default.removeItem(atPath: expected)
                expired += receipt.bytes
                try store.audit(Activity("expired", "Permanently removed expired quarantined cache.", paths: [expected], bytes: receipt.bytes, freeBefore: free, freeAfter: freeBytes(at: store.base.path)))
            }
        }
    }
    public func runSchedules() throws {
        try store.locked("scheduler") {
            let settings = try store.settings()
            guard !settings.paused else { return }
            for rule in settings.rules {
                guard rule.enabled, rule.intervalHours >= 1, rule.intervalHours <= 720, rule.minimumAgeDays >= 7, rule.minimumAgeDays <= 3650, rule.maximumGB.isFinite, rule.maximumGB > 0, rule.maximumGB <= 1000, rule.freeSpaceBelowGB.isFinite, rule.freeSpaceBelowGB >= 0, rule.freeSpaceBelowGB <= 10000, rule.candidateAboveGB.isFinite, rule.candidateAboveGB >= 0, rule.candidateAboveGB <= 10000,
                      rule.lastRun.map({ Date().timeIntervalSince($0) >= Double(rule.intervalHours) * 3600 }) ?? true else { continue }
                do {
                    let current = try store.settings()
                    guard !current.paused, current.rules.contains(rule) else { continue }
                    let plan = try preview(root: rule.root, ageDays: rule.minimumAgeDays)
                    let pressure = freeBytes(at: rule.root) < Int64(rule.freeSpaceBelowGB * 1_000_000_000)
                    let threshold = plan.bytes >= Int64(rule.candidateAboveGB * 1_000_000_000)
                    if pressure || threshold {
                        if rule.automatic { _ = try quarantine(plan, maximumBytes: Int64(rule.maximumGB * 1_000_000_000), authorizedRule: rule) }
                        else { try store.write(plan.id.uuidString, to: "review-request.json"); try store.audit(Activity("review needed", "\(rule.name): threshold met. Preview ready in the app.", paths: [rule.root], bytes: plan.bytes)) }
                    } else { try store.audit(Activity("monitor", "\(rule.name): checked; thresholds not met.", paths: [rule.root], bytes: plan.bytes)) }
                } catch { try store.audit(Activity("deferred", "\(rule.name): \(error.localizedDescription)", paths: [rule.root])) }
                // Merge timestamp into current settings so a pause or edit made during the run is preserved.
                try store.locked("settings") {
                    var latest = try store.settings()
                    if let i = latest.rules.firstIndex(where: { $0.id == rule.id }) { latest.rules[i].lastRun = Date() }
                    try store.write(latest, to: "settings.json")
                }
            }
            do { try expireQuarantine() } catch { try store.audit(Activity("expiry deferred", error.localizedDescription)) }
        }
    }
}
