import XCTest
@testable import Studi0DiskCore

final class FolderWorkspaceTests: XCTestCase {
    func testPersistentTabsKeepNamesLocationsAndWatchPreferences() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let store = try DiskStore(base: base)
        var tab = FolderWorkspace(name: "Archive drive", path: "/Volumes/Archive", watchMinutes: 60)
        tab.lastChecked = Date(timeIntervalSince1970: 1000)
        try store.write([tab], to: "folder-tabs.json")
        let loaded = try store.read("folder-tabs.json", as: [FolderWorkspace].self)
        XCTAssertEqual(loaded, [tab])
        XCTAssertFalse(tab.isDue(at: Date(timeIntervalSince1970: 4599)))
        XCTAssertTrue(tab.isDue(at: Date(timeIntervalSince1970: 4600)))
        tab.watchMinutes = 0
        XCTAssertFalse(tab.isDue(at: .distantFuture))
    }
    func testFolderSnapshotsStaySeparateAndActivateForAITools() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let store = try DiskStore(base: base)
        let a = FolderWorkspace(path: "/a"), b = FolderWorkspace(path: "/b")
        let first = ScanSnapshot(root: DiskNode(path: "/a", directory: true, logical: 10, allocated: 20), warnings: [], omitted: 0, complete: true, duration: 1)
        let second = ScanSnapshot(root: DiskNode(path: "/b", directory: true, logical: 30, allocated: 40), warnings: [], omitted: 0, complete: true, duration: 1)
        try store.saveScan(first, scope: .custom, folderID: a.id)
        try store.saveScan(second, scope: .custom, folderID: b.id)
        XCTAssertEqual(try store.read(a.snapshotName, as: ScanSnapshot.self).id, first.id)
        XCTAssertEqual(try store.read(b.snapshotName, as: ScanSnapshot.self).id, second.id)
        try store.activateFolder(a.id)
        XCTAssertEqual(try store.loadScan().id, first.id)
        XCTAssertEqual(try store.read(b.snapshotName, as: ScanSnapshot.self).id, second.id)
        let mode = try FileManager.default.attributesOfItem(atPath: base.appendingPathComponent(a.snapshotName).path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
    }
}
