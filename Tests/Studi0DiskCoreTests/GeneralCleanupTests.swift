import XCTest
@testable import Studi0DiskCore

extension CoreTests {
    func testOrdinaryFileOutsideGitCanBeAssessedQuarantinedAndRestored() throws {
        let file = fixture.appendingPathComponent("Personal notes.txt")
        let text = Data("Original personal data".utf8); try text.write(to: file)
        let assessment = try engine.assessItem(file.path)
        XCTAssertFalse(assessment.directory); XCTAssertNil(assessment.blockedReason)
        XCTAssertEqual(assessment.risk, .personal); XCTAssertFalse(assessment.choices.contains(.delete))
        XCTAssertThrowsError(try engine.performItemCleanup(assessment, choice: .delete))
        let result = try engine.performItemCleanup(assessment, choice: .quarantine)
        let receipt = try XCTUnwrap(result.receipts.first)
        XCTAssertEqual(receipt.manualItem, true); XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        try engine.restore(receipt)
        XCTAssertEqual(try Data(contentsOf: file), text)
    }
    func testReceiptNamedFileCannotOverwriteItsRecoveryMetadata() throws {
        let file = fixture.appendingPathComponent("receipt.json")
        let data = Data("Synthetic original file".utf8); try data.write(to: file)
        let assessment = try engine.assessItem(file.path)
        let receipt = try XCTUnwrap(engine.performItemCleanup(assessment, choice: .quarantine).receipts.first)
        XCTAssertEqual(engine.receipts().count, 1)
        XCTAssertEqual(try engine.validatedReceipt(receipt).original, file.path)
        try engine.restore(receipt)
        XCTAssertEqual(try Data(contentsOf: file), data)
    }
    func testGeneralFolderNeedsNoGitOrProjectMarkers() throws {
        let folder = fixture.appendingPathComponent("Pictures")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try Data("Synthetic photo".utf8).write(to: folder.appendingPathComponent("image.jpg"))
        let assessment = try engine.assessItem(folder.path)
        XCTAssertTrue(assessment.directory); XCTAssertNil(assessment.blockedReason)
        let result = try engine.performItemCleanup(assessment, choice: .quarantine)
        try engine.restore(XCTUnwrap(result.receipts.first))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("image.jpg").path))
    }
    func testManualRebuildableCleanupCanPermanentlyDeleteWithoutHoldingPeriod() throws {
        let build = try cache()
        let assessment = try engine.assessItem(build.path)
        XCTAssertEqual(assessment.risk, .rebuildable)
        let result = try engine.performItemCleanup(assessment, choice: .delete)
        XCTAssertEqual(result.deleted, 1); XCTAssertTrue(result.receipts.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.path)); XCTAssertTrue(engine.receipts().isEmpty)
    }
    func testEmptyFolderOffersChoiceButSecurityAndSystemRootsStayProtected() throws {
        let empty = fixture.appendingPathComponent("Empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: false)
        let assessment = try engine.assessItem(empty.path)
        XCTAssertEqual(assessment.risk, .uncertain); XCTAssertEqual(assessment.recommended, .skip)
        XCTAssertEqual(try engine.performItemCleanup(assessment, choice: .delete).deleted, 1)
        for path in ["/", "/System", NSHomeDirectory(), store.base.path] {
            let protected = try engine.assessItem(path)
            XCTAssertNotNil(protected.blockedReason)
            XCTAssertThrowsError(try engine.performItemCleanup(protected, choice: .quarantine))
        }
        let key = fixture.appendingPathComponent("signing.pem"); try Data("synthetic".utf8).write(to: key)
        XCTAssertNotNil(try engine.assessItem(key.path).blockedReason)
        let environment = fixture.appendingPathComponent(".env.production")
        try Data("synthetic environment fixture".utf8).write(to: environment)
        XCTAssertNotNil(try engine.assessItem(environment.path).blockedReason)
    }
    func testGeneralCleanupRejectsChangedItemAndLinkedPaths() throws {
        let file = fixture.appendingPathComponent("notes.txt"); try Data("old".utf8).write(to: file)
        let assessment = try engine.assessItem(file.path)
        try Data("new content".utf8).write(to: file)
        XCTAssertThrowsError(try engine.performItemCleanup(assessment, choice: .quarantine))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        let link = fixture.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: file.path)
        XCTAssertNotNil(try engine.assessItem(link.path).blockedReason)
        var expired = try engine.assessItem(file.path); expired.created = Date().addingTimeInterval(-4000)
        XCTAssertThrowsError(try engine.performItemCleanup(expired, choice: .quarantine))
    }
    func testManualPersonalQuarantineNeverExpiresUnderCacheRules() throws {
        let file = fixture.appendingPathComponent("notes.txt"); try Data("personal".utf8).write(to: file)
        let assessment = try engine.assessItem(file.path)
        var receipt = try XCTUnwrap(engine.performItemCleanup(assessment, choice: .quarantine).receipts.first)
        receipt.date = Date().addingTimeInterval(-40 * 86400)
        try store.write(receipt, to: "quarantine/\(receipt.id.uuidString)/receipt.json")
        var settings = Settings(); settings.paused = false; settings.expiryEnabled = true; try store.saveSettings(settings)
        try engine.expireQuarantine()
        XCTAssertTrue(FileManager.default.fileExists(atPath: receipt.stored))
        try engine.restore(receipt)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }
    func testRealOpenFileCheckProtectsAnOrdinaryFile() throws {
        let file = fixture.appendingPathComponent("open.txt"); try Data("in use".utf8).write(to: file)
        let handle = try FileHandle(forReadingFrom: file); defer { try? handle.close() }
        let actual = CleanupEngine(store: store, buildIsActive: { false })
        let assessment = try actual.assessItem(file.path)
        XCTAssertThrowsError(try actual.performItemCleanup(assessment, choice: .quarantine))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }
    func testExternalVolumeQuarantineKeepsPayloadOnItsVolumeAndRestores() throws {
        guard let mount = ProcessInfo.processInfo.environment["STUDI0DISK_TEST_VOLUME"] else { throw XCTSkip("Run separately with a disposable mounted image.") }
        let file = URL(fileURLWithPath: mount).appendingPathComponent("Disposable notes.txt")
        let data = Data("External fixture".utf8); try data.write(to: file)
        let assessment = try engine.assessItem(file.path)
        XCTAssertNil(assessment.blockedReason)
        let receipt = try XCTUnwrap(engine.performItemCleanup(assessment, choice: .quarantine).receipts.first)
        XCTAssertTrue(receipt.stored.hasPrefix(URL(fileURLWithPath: assessment.path).deletingLastPathComponent().path + "/.studi0disk-quarantine-"), "Payload: \(receipt.stored); original: \(assessment.path)")
        XCTAssertFalse(receipt.stored.hasPrefix(store.base.path + "/"))
        XCTAssertEqual(try engine.validatedReceipt(receipt).stored, receipt.stored)
        try engine.restore(receipt); XCTAssertEqual(try Data(contentsOf: file), data)
    }
}
