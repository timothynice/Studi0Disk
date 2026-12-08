import XCTest
@testable import Studi0DiskCore

final class CoreTests: XCTestCase {
    var fixture: URL!
    var project: URL!
    var store: DiskStore!
    var engine: CleanupEngine!
    override func setUpWithError() throws {
        fixture = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".studi0disk-test-" + UUID().uuidString)
        project = fixture.appendingPathComponent("Project")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        _ = try Command.run("/usr/bin/git", ["init", "-q", project.path])
        try Data("// swift-tools-version: 6.0".utf8).write(to: project.appendingPathComponent("Package.swift"))
        store = try DiskStore(base: fixture.appendingPathComponent("State")); engine = CleanupEngine(store: store, buildIsActive: { false }, openFiles: { _ in 1 })
    }
    override func tearDownWithError() throws { if let fixture { try FileManager.default.removeItem(at: fixture) } }
    func cache(_ name: String = ".build") throws -> URL {
        let url = project.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: url.appendingPathComponent("workspace-state.json"))
        try Data(repeating: 42, count: 8192).write(to: url.appendingPathComponent("object.o"))
        try age(url); return url
    }
    func age(_ url: URL) throws {
        let old = Date().addingTimeInterval(-30 * 86400)
        let children = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? []
        for item in children.reversed() { try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: item.path) }
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
    }
    func testScanTotalsNoSymlinksAndHardLinkDeduplication() throws {
        let target = project.appendingPathComponent("data.bin")
        try Data(repeating: 7, count: 10000).write(to: target)
        try FileManager.default.linkItem(at: target, to: project.appendingPathComponent("hardlink"))
        try FileManager.default.createSymbolicLink(atPath: project.appendingPathComponent("loop").path, withDestinationPath: project.path)
        let scan = try DiskScanner().scan(project.path)
        XCTAssertTrue(scan.complete); XCTAssertEqual(scan.omitted, 1)
        let nodes = scan.root.children.filter { ["data.bin", "hardlink"].contains($0.name) }
        XCTAssertEqual(nodes.reduce(0) { $0 + $1.logical }, 10000)
        XCTAssertNil(scan.root.find(project.appendingPathComponent("loop").path))
        XCTAssertEqual(scan.root.logical, scan.root.children.reduce(0) { $0 + $1.logical })
    }
    func testCancellationPreservesCallerSnapshot() throws {
        let scanner = DiskScanner(); scanner.cancel()
        XCTAssertThrowsError(try scanner.scan(project.path))
    }
    func testCompressedSnapshotRoundTrip() throws {
        _ = try cache()
        let scan = try DiskScanner().scan(project.path)
        try store.saveScan(scan)
        XCTAssertEqual(store.snapshotURL.pathExtension, "lzfse")
        let loaded = try store.loadScan()
        XCTAssertEqual(loaded.id, scan.id); XCTAssertEqual(loaded.root.path, scan.root.path)
        XCTAssertEqual(loaded.root.logical, scan.root.logical)
        XCTAssertEqual(loaded.root.files, scan.root.files)
    }
    func testScanLimitReportsPartial() throws {
        _ = try cache()
        let scan = try DiskScanner().scan(project.path, limit: 2)
        XCTAssertFalse(scan.complete); XCTAssertGreaterThan(scan.omitted, 0); XCTAssertFalse(scan.warnings.isEmpty)
    }
    func testRootBoundaryAndProtectedScopes() throws {
        XCTAssertFalse(PathSafety.contains("/Users/a/project-other", in: "/Users/a/project"))
        XCTAssertThrowsError(try PathSafety.safeRoot(NSHomeDirectory()))
        XCTAssertThrowsError(try PathSafety.safeRoot("/"))
        XCTAssertThrowsError(try PathSafety.safeRoot(NSHomeDirectory() + "/Library"))
    }
    func testOnlyConfirmedOldUntrackedCachesQualify() throws {
        let build = try cache()
        let plan = try engine.preview(root: project.path)
        XCTAssertEqual(plan.candidates.map(\.path), [build.path]); XCTAssertGreaterThan(plan.bytes, 0)
        XCTAssertThrowsError(try engine.preview(root: project.path, ageDays: 1))
        try Data("source".utf8).write(to: build.appendingPathComponent("recent.swift"))
        XCTAssertTrue(try engine.preview(root: project.path).candidates.isEmpty)
    }
    func testTrackedAndProtectedReleaseDataNeverQualify() throws {
        let build = try cache()
        _ = try Command.run("/usr/bin/git", ["-C", project.path, "add", ".build/object.o"])
        XCTAssertTrue(try engine.preview(root: project.path).candidates.isEmpty)
        _ = try Command.run("/usr/bin/git", ["-C", project.path, "rm", "--cached", ".build/object.o"])
        let archive = build.appendingPathComponent("Release.xcarchive")
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true); try age(build)
        XCTAssertTrue(try engine.preview(root: project.path).candidates.isEmpty)
    }
    func testUnconfirmedAndSymlinkedCachesExcluded() throws {
        let build = try cache()
        try FileManager.default.removeItem(at: build.appendingPathComponent("workspace-state.json")); try age(build)
        XCTAssertTrue(try engine.preview(root: project.path).candidates.isEmpty)
        try Data("{}".utf8).write(to: build.appendingPathComponent("workspace-state.json"))
        try FileManager.default.createSymbolicLink(atPath: build.appendingPathComponent("link").path, withDestinationPath: project.appendingPathComponent("Package.swift").path); try age(build)
        XCTAssertTrue(try engine.preview(root: project.path).candidates.isEmpty)
    }
    func testQuarantineAndRestoreRoundTripAndAudit() throws {
        let build = try cache(), plan = try engine.preview(root: project.path)
        let receipts = try engine.quarantine(plan, maximumBytes: plan.bytes)
        XCTAssertEqual(receipts.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: receipts[0].stored))
        try engine.restore(receipts[0])
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.appendingPathComponent("object.o").path))
        XCTAssertTrue(store.activity().contains { $0.kind == "restored" })
    }
    func testChangedPlanAndSafetyCapDoNotMoveFiles() throws {
        let build = try cache(), plan = try engine.preview(root: project.path)
        XCTAssertThrowsError(try engine.quarantine(plan, maximumBytes: 1))
        try Data("changed".utf8).write(to: build.appendingPathComponent("object.o"))
        XCTAssertTrue(try engine.quarantine(plan, maximumBytes: plan.bytes).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
    }
    func testRestoreNeverOverwritesRegeneratedCache() throws {
        _ = try cache(); let plan = try engine.preview(root: project.path)
        let receipt = try XCTUnwrap(engine.quarantine(plan, maximumBytes: plan.bytes).first)
        _ = try cache()
        XCTAssertThrowsError(try engine.restore(receipt))
        XCTAssertTrue(FileManager.default.fileExists(atPath: receipt.stored))
    }
    func testPauseAndRuleRevocationFailClosed() throws {
        let build = try cache(); let plan = try engine.preview(root: project.path)
        var rule = CleanupRule(name: "test", root: project.path); rule.enabled = true; rule.automatic = true
        var settings = Settings(); settings.rules = [rule]; try store.saveSettings(settings)
        XCTAssertThrowsError(try engine.quarantine(plan, maximumBytes: plan.bytes, authorizedRule: rule))
        settings.paused = false; settings.rules = []; try store.saveSettings(settings)
        XCTAssertThrowsError(try engine.quarantine(plan, maximumBytes: plan.bytes, authorizedRule: rule))
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
    }
    func testSchedulerReviewModeAndInterval() throws {
        let build = try cache()
        var rule = CleanupRule(name: "review", root: project.path); rule.enabled = true; rule.candidateAboveGB = 0
        var settings = Settings(); settings.paused = false; settings.rules = [rule]; try store.saveSettings(settings)
        try engine.runSchedules()
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
        XCTAssertTrue(store.activity().contains { $0.kind == "review needed" })
        XCTAssertNotNil(try store.settings().rules[0].lastRun)
        let count = store.activity().count; try engine.runSchedules(); XCTAssertEqual(store.activity().count, count)
    }
    func testExpiryDisabledByDefaultAndPausedStopsExpiry() throws {
        _ = try cache(); let plan = try engine.preview(root: project.path)
        var receipt = try XCTUnwrap(engine.quarantine(plan, maximumBytes: plan.bytes).first)
        receipt.date = Date().addingTimeInterval(-20 * 86400)
        try store.write(receipt, to: "quarantine/\(receipt.id.uuidString)/receipt.json")
        try engine.expireQuarantine(); XCTAssertTrue(FileManager.default.fileExists(atPath: receipt.stored))
        var settings = Settings(); settings.expiryEnabled = true; try store.saveSettings(settings)
        try engine.expireQuarantine(); XCTAssertTrue(FileManager.default.fileExists(atPath: receipt.stored))
        settings.paused = false; try store.saveSettings(settings)
        try engine.expireQuarantine(); XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.stored))
        XCTAssertTrue(store.activity().contains { $0.kind == "expired" })
    }
    func testTreemapAreaAndBounds() {
        let children = [10,20,30,40].enumerated().map { DiskNode(path: "/root/\($0.offset)", directory: false, allocated: Int64($0.element)) }
        let root = DiskNode(path: "/root", directory: true, allocated: 100, children: children)
        let rects = Treemap.layout(root, width: 1000, height: 600).filter { $0.depth == 1 }
        XCTAssertEqual(rects.count, 4)
        XCTAssertEqual(rects.reduce(0) { $0 + $1.width * $1.height }, 600000, accuracy: 0.01)
        for r in rects { XCTAssertGreaterThanOrEqual(r.x, 0); XCTAssertGreaterThanOrEqual(r.y, 0); XCTAssertLessThanOrEqual(r.x + r.width, 1000.001); XCTAssertLessThanOrEqual(r.y + r.height, 600.001) }
    }
    func testActiveBuildAndOpenFilesDeferCleanup() throws {
        let build = try cache(), plan = try engine.preview(root: project.path)
        let busy = CleanupEngine(store: store, buildIsActive: { true }, openFiles: { _ in 1 })
        XCTAssertThrowsError(try busy.quarantine(plan, maximumBytes: plan.bytes))
        let opened = CleanupEngine(store: store, buildIsActive: { false }, openFiles: { _ in 0 })
        XCTAssertTrue(try opened.quarantine(plan, maximumBytes: plan.bytes).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
    }
    func testLockPreventsOverlappingOperations() throws {
        try store.locked { XCTAssertThrowsError(try store.locked { () }) }
    }
}
