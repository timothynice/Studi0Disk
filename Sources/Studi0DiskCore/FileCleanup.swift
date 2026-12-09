import Foundation
import Darwin

/// A local, metadata-only assessment of one explicitly selected filesystem item.
/// General files never enter background rules or automatic quarantine expiry.
public struct ItemCleanupAssessment: Identifiable, Sendable {
    public var id = UUID()
    public var created = Date()
    public let path: String
    public let directory: Bool
    public let bytes: Int64
    public let logicalBytes: Int64
    public let newest: Date
    public let changed: Date
    public let inode: UInt64
    public let device: UInt64
    public let risk: CleanupRisk
    public let explanation: String
    public let blockedReason: String?
    public var choices: [CleanupDisposition] { blockedReason == nil ? risk.choices : [.skip] }
    public var recommended: CleanupDisposition { blockedReason == nil ? risk.recommended : .skip }
}

extension CleanupEngine {
    private func protectedItem(_ path: String) -> String? {
        let home = NSHomeDirectory()
        let roots = ["/", "/Users", "/Volumes", "/Applications", "/Library", "/private", "/private/var", "/private/var/folders", home, home + "/Library"]
        if roots.contains(path) || URL(fileURLWithPath: path).deletingLastPathComponent().path == "/Volumes" {
            return "This is a system, volume or account root. Choose a specific item inside it instead."
        }
        for root in ["/System", "/bin", "/sbin", "/usr", "/dev", "/private/etc", "/private/var/db", "/Library/Keychains", home + "/Library/Keychains"] where PathSafety.contains(path, in: root) {
            return "macOS or security-critical data is protected. Use System Settings or the owning application to manage it."
        }
        let parts = URL(fileURLWithPath: path).pathComponents
        if parts.contains(where: { [".ssh", ".gnupg", ".aws", ".codex", ".claude", ".studi0disk-quarantine-\(getuid())"].contains($0) }) {
            return "Credentials, agent settings and recovery storage are protected. Use the owning application to manage them."
        }
        let backups = store.base.deletingLastPathComponent().appendingPathComponent("Studi0Disk Backups").path
        if [store.base.path, backups].contains(where: { PathSafety.contains(path, in: $0) || PathSafety.contains($0, in: path) }) {
            return "Studi0Disk's state and recovery data are protected."
        }
        if sensitiveName(URL(fileURLWithPath: path).lastPathComponent) { return "This item may contain credentials or signing material. Manage it in its owning application." }
        return nil
    }
    private func sensitiveName(_ name: String) -> Bool {
        let name = name.lowercased()
        return name.hasPrefix(".studi0disk-quarantine-") || [".ssh", ".gnupg", ".aws", ".codex", ".claude", "keychains", ".env", ".netrc", ".npmrc", ".git-credentials"].contains(name) || name.hasPrefix(".env.") || [".p8", ".p12", ".pfx", ".pem", ".key", ".mobileprovision", ".provisionprofile", ".keychain", ".keychain-db"].contains(where: name.hasSuffix)
    }
    private func containsSensitiveItem(_ node: DiskNode) -> Bool {
        sensitiveName(node.name) || node.children.contains(where: containsSensitiveItem)
    }
    private func verifiedBuildItem(_ path: String) throws -> Candidate? {
        var parent = URL(fileURLWithPath: path).deletingLastPathComponent()
        while parent.path != "/" {
            if FileManager.default.fileExists(atPath: parent.appendingPathComponent(".git").path) {
                return try candidate(path, root: parent.path, cutoff: Date().addingTimeInterval(-14 * 86400))
            }
            parent.deleteLastPathComponent()
        }
        return nil
    }
    public func assessItem(_ input: String, scanner: DiskScanner = DiskScanner()) throws -> ItemCleanupAssessment {
        let path = URL(fileURLWithPath: (input as NSString).expandingTildeInPath).standardizedFileURL.path
        var st = stat()
        guard lstat(path, &st) == 0 else { throw DiskError.message("This item is unavailable or cannot be inspected.") }
        let isDirectory = st.st_mode & S_IFMT == S_IFDIR
        func assessment(_ risk: CleanupRisk, _ explanation: String, blocked: String? = nil, node: DiskNode? = nil) -> ItemCleanupAssessment {
            ItemCleanupAssessment(path: path, directory: isDirectory, bytes: node?.allocated ?? Int64(st.st_blocks) * 512, logicalBytes: node?.logical ?? Int64(st.st_size),
                                  newest: node?.newest ?? Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec)),
                                  changed: Date(timeIntervalSince1970: Double(st.st_ctimespec.tv_sec) + Double(st.st_ctimespec.tv_nsec) / 1_000_000_000),
                                  inode: UInt64(st.st_ino), device: UInt64(st.st_dev), risk: risk, explanation: explanation, blockedReason: blocked)
        }
        if let blocked = protectedItem(path) { return assessment(.personal, "", blocked: blocked) }
        guard PathSafety.canonical(path) == path, isDirectory || st.st_mode & S_IFMT == S_IFREG else {
            return assessment(.personal, "", blocked: "Linked paths and special filesystem objects cannot be cleaned up here. Select the real file or folder.")
        }
        let scan = try scanner.scan(path, limit: 200_000)
        guard scan.complete, scan.omitted == 0, scan.warnings.isEmpty else {
            return assessment(.personal, "", blocked: "The complete item could not be verified (unreadable, linked, mounted or more than 200,000 entries). Choose a smaller readable item or use its owning app.", node: scan.root)
        }
        if containsSensitiveItem(scan.root) {
            return assessment(.personal, "", blocked: "This item contains security-sensitive data. Its contents are protected from bulk cleanup.", node: scan.root)
        }
        if let known = try verifiedBuildItem(path) {
            return assessment(known.risk, known.risk.impact, node: scan.root)
        }
        let home = NSHomeDirectory()
        func preservesHistory(_ node: DiskNode) -> Bool {
            [".git"].contains(node.name) || [".xcresult", ".xcarchive"].contains(where: node.name.hasSuffix) || node.children.contains(where: preservesHistory)
        }
        let uncertain = !preservesHistory(scan.root) && (PathSafety.contains(path, in: home + "/Downloads") || PathSafety.contains(path, in: home + "/Library/Caches") || (isDirectory && scan.root.children.isEmpty))
        let risk: CleanupRisk = uncertain ? .uncertain : .personal
        var impact = risk.impact
        if path.hasSuffix(".app") { impact = "Moving this application can break launching, updates and links to it. Its separate support files remain on disk. Use the app's uninstaller when available. Quarantine preserves the application for recovery." }
        else if PathSafety.contains(path, in: home + "/Library") { impact += " Application support, preferences and session state may be affected. Quit the owning application first." }
        else if PathSafety.contains(path, in: home + "/Downloads") { impact += " A Downloads location does not prove that an item is disposable or backed up." }
        return assessment(risk, impact, node: scan.root)
    }
    private func manualStorageDirectory(_ item: ItemCleanupAssessment, id: UUID) throws -> URL {
        var baseStat = stat()
        guard stat(store.base.path, &baseStat) == 0 else { throw DiskError.message("Recovery storage is unavailable.") }
        if UInt64(baseStat.st_dev) == item.device { return store.base.appendingPathComponent("quarantine/\(id.uuidString)") }
        // Keep an external-volume move atomic; recovery metadata remains in the local store.
        let root = URL(fileURLWithPath: item.path).deletingLastPathComponent().appendingPathComponent(".studi0disk-quarantine-\(getuid())")
        if !FileManager.default.fileExists(atPath: root.path) { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]) }
        var st = stat()
        guard lstat(root.path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR, st.st_uid == getuid(), st.st_mode & 0o077 == 0, UInt64(st.st_dev) == item.device, PathSafety.canonical(root.path) == root.path else { throw DiskError.message("Same-volume recovery storage could not be verified.") }
        return root.appendingPathComponent(id.uuidString)
    }
    public func validatedReceipt(_ receipt: QuarantineReceipt) throws -> QuarantineReceipt {
        let saved = try store.read("quarantine/\(receipt.id.uuidString)/receipt.json", as: QuarantineReceipt.self)
        let name = URL(fileURLWithPath: saved.original).lastPathComponent
        let local = store.base.appendingPathComponent("quarantine/\(saved.id.uuidString)").appendingPathComponent(saved.manualItem == true ? "contents/" + name : name).path
        let external = URL(fileURLWithPath: saved.original).deletingLastPathComponent().appendingPathComponent(".studi0disk-quarantine-\(getuid())/\(saved.id.uuidString)/contents").appendingPathComponent(name).path
        guard saved.original == receipt.original, saved.stored == receipt.stored,
              saved.stored == local || (saved.manualItem == true && saved.stored == external), PathSafety.canonical(saved.stored) == saved.stored else { throw DiskError.message("Recovery path changed.") }
        var st = stat()
        guard lstat(saved.stored, &st) == 0, UInt64(st.st_ino) == saved.inode, UInt64(st.st_dev) == saved.device else { throw DiskError.message("Recovery item identity changed.") }
        return saved
    }
    public func performItemCleanup(_ item: ItemCleanupAssessment, choice: CleanupDisposition) throws -> CleanupOutcome {
        try store.locked {
            var outcome = CleanupOutcome()
            guard choice != .skip else { outcome.skipped = 1; return outcome }
            guard Date().timeIntervalSince(item.created) < 3600, item.blockedReason == nil, item.choices.contains(choice) else { throw DiskError.message("Assessment expired or this action is not allowed. Inspect the item again.") }
            let fresh = try assessItem(item.path)
            guard fresh.blockedReason == nil, fresh.choices.contains(choice), fresh.risk == item.risk,
                  fresh.inode == item.inode, fresh.device == item.device, fresh.newest == item.newest, fresh.changed == item.changed,
                  fresh.bytes == item.bytes, fresh.logicalBytes == item.logicalBytes else { throw DiskError.message("The item changed or its risk could not be verified. Inspect it again before acting.") }
            guard try openFiles(item.path) == 1 else { throw DiskError.message("The item is in use, or open files could not be checked. Quit the owning app first.") }
            if fresh.risk == .rebuildable || fresh.risk == .review { guard try !buildIsActive() else { throw DiskError.message("An active build is using development tools. Try again after it finishes.") } }
            let id = UUID()
            let storage = try manualStorageDirectory(fresh, id: id)
            try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            let index = store.base.appendingPathComponent("quarantine/\(id.uuidString)")
            if storage.path != index.path { try FileManager.default.createDirectory(at: index, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]) }
            let contents = storage.appendingPathComponent("contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            let destination = contents.appendingPathComponent(URL(fileURLWithPath: item.path).lastPathComponent)
            var receipt = QuarantineReceipt(id: id, date: Date(), original: item.path, stored: destination.path, bytes: item.bytes, inode: item.inode, device: item.device)
            receipt.manualItem = true
            try store.write(receipt, to: "quarantine/\(id.uuidString)/receipt.json")
            try store.audit(Activity("intent", "\(choice.title): explicitly selected \(fresh.risk.title). \(fresh.explanation)", paths: [item.path, destination.path], bytes: item.bytes))
            var current = stat()
            guard PathSafety.canonical(item.path) == item.path, lstat(item.path, &current) == 0,
                  UInt64(current.st_ino) == item.inode, UInt64(current.st_dev) == item.device else { throw DiskError.message("The selected path changed before the move. Inspect it again.") }
            guard rename(item.path, destination.path) == 0 else { throw DiskError.message("Could not move the item. Check folder permissions and try again.") }
            _ = try validatedReceipt(receipt)
            if choice == .quarantine {
                outcome.receipts = [receipt]
                try store.audit(Activity("quarantined", "Recoverable manual quarantine; automatic expiry is disabled for this item. Moving it does not reclaim disk space.", paths: [item.path, destination.path], bytes: item.bytes))
            } else {
                _ = try validatedReceipt(receipt)
                let staged = try DiskScanner().scan(destination.path, limit: 200_000)
                guard staged.complete, staged.omitted == 0, staged.warnings.isEmpty, staged.root.allocated == item.bytes, staged.root.logical == item.logicalBytes,
                      staged.root.newest == item.newest, !containsSensitiveItem(staged.root), try openFiles(destination.path) == 1 else { throw DiskError.message("The staged item changed or became active. It remains in Quarantine for recovery.") }
                if fresh.risk == .rebuildable || fresh.risk == .review { guard try !buildIsActive() else { throw DiskError.message("A build started. The staged item remains in Quarantine.") } }
                let before = freeBytes(at: storage.path)
                try store.audit(Activity("delete intent", "Permanently deleting the exact locally reviewed item.", paths: [item.path], bytes: item.bytes))
                do { try FileManager.default.removeItem(at: destination) }
                catch { try? store.audit(Activity("delete interrupted", "Any remaining quarantined data may be incomplete.", paths: [destination.path])); throw error }
                outcome.deleted = 1; outcome.deletedBytes = item.bytes
                try store.audit(Activity("deleted", "Permanently removed the locally reviewed item. Allocated bytes are an estimate.", paths: [item.path], bytes: item.bytes, freeBefore: before, freeAfter: freeBytes(at: storage.path)))
            }
            return outcome
        }
    }
}
