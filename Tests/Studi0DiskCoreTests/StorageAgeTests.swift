import XCTest
@testable import Studi0DiskCore

final class StorageAgeTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func file(_ name: String, days: Double, bytes: Int64 = 100) -> DiskNode {
        DiskNode(path: "/fixture/" + name, directory: false, logical: bytes * 2, allocated: bytes, modified: now.addingTimeInterval(-days * 86_400))
    }
    func testAgeBandBoundariesAndUnknownDates() {
        for (days, expected) in [(0.0, StorageAgeBand.recent), (29.9, .recent), (30, .months), (180, .halfYear), (365, .year), (730, .years)] {
            XCTAssertEqual(StorageAgeBand.band(file("sample", days: days), now: now), expected)
        }
        XCTAssertEqual(StorageAgeBand.band(file("future", days: -1), now: now), .unknown)
        XCTAssertEqual(StorageAgeBand.band(DiskNode(path: "/unknown", directory: false), now: now), .unknown)
    }
    func testFolderUsesNewestDescendantRatherThanItsOwnOlderDate() {
        let folder = DiskNode(path: "/folder", directory: true, modified: now.addingTimeInterval(-900 * 86_400), newest: now.addingTimeInterval(-2 * 86_400))
        XCTAssertEqual(StorageAgeBand.band(folder, now: now), .recent)
    }
    func testDateSortKeepsUnknownLastAndUsesDeterministicTies() {
        let old = file("old", days: 900), recent = file("recent", days: 1), tie = file("a-tie", days: 900)
        let unknown = DiskNode(path: "/unknown", directory: false, allocated: 999)
        let values = [recent, unknown, old, tie]
        XCTAssertEqual(StorageEntrySort.oldest.sorted(values, allocated: true, now: now).map(\.name), ["a-tie", "old", "recent", "unknown"])
        XCTAssertEqual(StorageEntrySort.newest.sorted(values, allocated: true, now: now).map(\.name), ["recent", "a-tie", "old", "unknown"])
        XCTAssertEqual(StorageEntrySort.largest.sorted(values, allocated: true, now: now).first?.path, "/unknown")
    }
    func testScannerKeepsNewestChangeWhenDeepChildrenAreSummarized() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("a/b")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let leaf = folder.appendingPathComponent("recent.txt")
        try Data([1]).write(to: leaf)
        let recent = now.addingTimeInterval(-86_400), old = now.addingTimeInterval(-900 * 86_400)
        try FileManager.default.setAttributes([.modificationDate: recent], ofItemAtPath: leaf.path)
        for url in [folder, root.appendingPathComponent("a"), root] {
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
        }
        let scan = try DiskScanner().scan(root.path, storedDepth: 1)
        let summarized = try XCTUnwrap(scan.root.children.first)
        XCTAssertTrue(summarized.children.isEmpty)
        XCTAssertEqual(summarized.newest.timeIntervalSince1970, recent.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(StorageAgeBand.band(summarized, now: now), .recent)
    }
}
