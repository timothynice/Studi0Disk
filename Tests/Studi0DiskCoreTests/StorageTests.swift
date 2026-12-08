import XCTest
@testable import Studi0DiskCore

final class StorageTests: XCTestCase {
    func node(_ path: String, _ bytes: Int64, children: [DiskNode] = []) -> DiskNode {
        DiskNode(path: path, directory: !children.isEmpty, logical: bytes * 2, allocated: bytes, children: children)
    }
    func testCompactScanCountsDeepBytesAndPreservesNormalPaths() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let nested = root.appendingPathComponent("a/b/c")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(repeating: 4, count: 32000).write(to: nested.appendingPathComponent("file"))
        let detailed = try DiskScanner().scan(root.path)
        let compact = try DiskScanner().scan(root.path, storedDepth: 1, presentationRoot: "/")
        XCTAssertEqual(compact.root.logical, detailed.root.logical)
        XCTAssertEqual(compact.root.allocated, detailed.root.allocated)
        XCTAssertEqual(compact.root.files, 1)
        XCTAssertEqual(compact.root.path, "/")
        XCTAssertEqual(compact.root.children.first?.path, "/a")
        XCTAssertTrue(compact.root.children.first?.children.isEmpty == true)
        XCTAssertTrue(compact.complete); XCTAssertEqual(compact.detailDepth, 1)
    }
    func testPartialSnapshotsContainOnlyCompletedChildren() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["a", "b"] {
            let dir = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(repeating: 4, count: 10000).write(to: dir.appendingPathComponent("file"))
        }
        final class Previews: @unchecked Sendable { var values: [ScanSnapshot] = [] }
        let previews = Previews()
        let final = try DiskScanner().scan(root.path, partial: { previews.values.append($0) })
        XCTAssertEqual(previews.values.count, 2)
        XCTAssertTrue(previews.values.allSatisfy { !$0.complete })
        XCTAssertEqual(previews.values.map { $0.root.logical }, [10000, 20000])
        XCTAssertEqual(previews.values.last?.root.logical, final.root.logical)
        XCTAssertTrue(final.complete)
    }
    func testScopeActivationSharesExactSnapshot() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try DiskStore(base: root)
        let first = ScanSnapshot(root: node("/a", 99), warnings: [], omitted: 0, complete: true, duration: 1)
        let second = ScanSnapshot(root: node("/b", 234), warnings: [], omitted: 0, complete: true, duration: 1)
        try store.saveScan(first, scope: .development)
        try store.saveScan(second, scope: .ai)
        try store.activateScope(.development)
        XCTAssertEqual(try store.loadScan().id, first.id)
        XCTAssertEqual(try store.loadScope(.ai).id, second.id)
    }
    func testVirtualToolGroupsResolveRealPathsAndParents() {
        let file = node("/home/.codex/sessions", 12)
        var tool = node("/home/@studi0disk/Codex", 12, children: [file]); tool.virtual = true
        var root = node("/home/@studi0disk/ai", 12, children: [tool]); root.virtual = true
        XCTAssertEqual(root.find(file.path)?.allocated, 12)
        XCTAssertEqual(root.parent(of: file.path)?.path, tool.path)
        XCTAssertEqual(root.parent(of: tool.path)?.path, root.path)
        XCTAssertNil(root.find("/other"))
    }
    func testOrbitUsesParentTotalsWithoutRenormalizingSmallEntries() {
        let a = node("/root/a", 60, children: [node("/root/a/one", 30), node("/root/a/two", 30)])
        let b = node("/root/b", 40)
        let root = node("/root", 100, children: [b, a])
        let sectors = StorageCharts.orbit(root, allocated: true)
        let firstRing = sectors.filter { $0.depth == 1 }
        XCTAssertEqual(firstRing.count, 2)
        XCTAssertEqual(firstRing[0].path, a.path)
        XCTAssertEqual(firstRing[0].end, Double.pi * 2 * 0.6, accuracy: 0.000001)
        XCTAssertEqual(firstRing.last!.end, Double.pi * 2, accuracy: 0.000001)
        let secondRing = sectors.filter { $0.depth == 2 }
        XCTAssertEqual(secondRing.first!.start, 0)
        XCTAssertEqual(secondRing.last!.end, firstRing[0].end, accuracy: 0.000001)
        XCTAssertTrue(secondRing.allSatisfy { $0.colorPath == a.path })
    }
    func testRankingUsesChosenSizeAndStableTieBreak() {
        var a = node("/r/a", 20); a.logical = 5
        var b = node("/r/b", 10); b.logical = 40
        let r = node("/r", 30, children: [a, b])
        XCTAssertEqual(StorageCharts.ranked(r, allocated: true).map(\.path), [a.path, b.path])
        XCTAssertEqual(StorageCharts.ranked(r, allocated: false).map(\.path), [b.path, a.path])
    }
    func testLegacySnapshotDecodesWithoutNewMetadata() throws {
        let snapshot = ScanSnapshot(root: node("/old", 1), warnings: [], omitted: 0, complete: true, duration: 1)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as! [String: Any]
        json.removeValue(forKey: "detailDepth")
        var root = json["root"] as! [String: Any]; root.removeValue(forKey: "virtual"); json["root"] = root
        let decoded = try JSONDecoder().decode(ScanSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.root.path, "/old"); XCTAssertNil(decoded.root.virtual); XCTAssertNil(decoded.detailDepth)
    }
    func testAIInventoryAggregatesDisjointToolRootsWithoutReadingContents() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for path in [".codex/sessions", ".claude/projects", "Library/Application Support/Codex/Cache"] {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(repeating: 7, count: 9000).write(to: url.appendingPathComponent("opaque"))
        }
        let scan = try AIStorage.scan(using: DiskScanner(), home: root.path)
        XCTAssertEqual(scan.root.logical, 27000)
        XCTAssertEqual(scan.root.children.count, 2)
        XCTAssertEqual(scan.root.children.first(where: { $0.name == "Codex" })?.logical, 18000)
        XCTAssertEqual(scan.root.find(root.path + "/.claude/projects/opaque")?.logical, 9000)
        XCTAssertTrue(scan.complete)
    }
}
