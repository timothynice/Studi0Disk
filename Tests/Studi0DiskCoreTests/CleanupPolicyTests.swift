import XCTest
@testable import Studi0DiskCore

extension CoreTests {
    func policyFixture(_ name: String) throws -> URL {
        let url = project.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Build"), withIntermediateDirectories: true)
        try Data("fixture".utf8).write(to: url.appendingPathComponent("info.plist"))
        try age(url)
        return url
    }
    func testRiskBasedMixedCleanupKeepsHistoryRecoverableAndReviewUntouched() throws {
        let build = try cache(), derived = try policyFixture("DerivedData"), history = try policyFixture(".codex-dev/Run.xcresult")
        let plan = try engine.preview(root: project.path)
        XCTAssertEqual(plan.candidates.count, 3)
        let choices = Dictionary(uniqueKeysWithValues: plan.candidates.map { ($0.path, $0.risk.recommended) })
        let result = try engine.execute(plan, choices: choices, maximumBytes: plan.bytes)
        XCTAssertEqual(result.deleted, 1); XCTAssertEqual(result.skipped, 1); XCTAssertEqual(result.receipts.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: derived.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: history.path))
        XCTAssertEqual(result.receipts.first?.original, history.path)
        try engine.restore(XCTUnwrap(result.receipts.first))
        XCTAssertTrue(FileManager.default.fileExists(atPath: history.path))
        XCTAssertTrue(store.activity().contains { $0.kind == "deleted" })
    }
    func testReviewItemRequiresChoiceAndCanBeExplicitlyDeleted() throws {
        let derived = try policyFixture("DerivedData")
        let plan = try engine.preview(root: project.path)
        XCTAssertEqual(plan.candidates.first?.risk, .review)
        XCTAssertEqual(try engine.execute(plan, choices: [:], maximumBytes: plan.bytes).deleted, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: derived.path))
        XCTAssertEqual(try engine.execute(plan, choices: [derived.path: .delete], maximumBytes: plan.bytes).deleted, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: derived.path))
    }
    func testHistoryCannotBeDirectlyDeletedEvenWithForgedCategory() throws {
        let history = try policyFixture(".codex-dev/Run.xcresult")
        var plan = try engine.preview(root: project.path)
        XCTAssertThrowsError(try engine.execute(plan, choices: [history.path: .delete], maximumBytes: plan.bytes))
        plan.candidates[0].kind = "Swift build cache"
        XCTAssertEqual(try engine.execute(plan, choices: [history.path: .delete], maximumBytes: plan.bytes).deleted, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: history.path))
    }
    func testPermanentDeletionHonorsCapExpiryChangesAndActiveFiles() throws {
        let build = try cache(); var plan = try engine.preview(root: project.path)
        let choices: [String: CleanupDisposition] = [build.path: .delete]
        XCTAssertThrowsError(try engine.execute(plan, choices: choices, maximumBytes: 1))
        plan.created = Date().addingTimeInterval(-4000)
        XCTAssertThrowsError(try engine.execute(plan, choices: choices, maximumBytes: plan.bytes))
        plan = try engine.preview(root: project.path)
        let opened = CleanupEngine(store: store, buildIsActive: { false }, openFiles: { _ in 0 })
        XCTAssertEqual(try opened.execute(plan, choices: choices, maximumBytes: plan.bytes).deleted, 0)
        let busy = CleanupEngine(store: store, buildIsActive: { true }, openFiles: { _ in 1 })
        XCTAssertThrowsError(try busy.execute(plan, choices: choices, maximumBytes: plan.bytes))
        try Data("recent".utf8).write(to: build.appendingPathComponent("object.o"))
        XCTAssertEqual(try engine.execute(plan, choices: choices, maximumBytes: plan.bytes).deleted, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
    }
    func testRuleMigrationDoesNotExpandExistingDeletionAuthorization() throws {
        var rule = CleanupRule(name: "legacy", root: project.path)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(rule)) as? [String: Any])
        json.removeValue(forKey: "riskBasedCleanup")
        rule = try JSONDecoder().decode(CleanupRule.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(rule.riskBasedCleanup)
        let build = try cache(); let plan = try engine.preview(root: project.path)
        rule.enabled = true; rule.automatic = true
        var settings = Settings(); settings.paused = false; settings.rules = [rule]; try store.saveSettings(settings)
        XCTAssertThrowsError(try engine.execute(plan, choices: [build.path: .delete], maximumBytes: plan.bytes, authorizedRule: rule))
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
        rule.candidateAboveGB = 0; settings.rules = [rule]; try store.saveSettings(settings)
        try engine.runSchedules()
        XCTAssertEqual(engine.receipts().count, 1)
        XCTAssertFalse(store.activity().contains { $0.kind == "deleted" })
    }
    func testRiskBasedAutomationDeletesOnlyRebuildableAndRequestsReview() throws {
        let build = try cache(), derived = try policyFixture("DerivedData")
        _ = try policyFixture(".codex-dev/Run.xcresult")
        var rule = CleanupRule(name: "risk based", root: project.path); rule.enabled = true; rule.automatic = true; rule.candidateAboveGB = 0
        var settings = Settings(); settings.paused = false; settings.rules = [rule]; try store.saveSettings(settings)
        try engine.runSchedules()
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: derived.path))
        XCTAssertEqual(engine.receipts().count, 1)
        XCTAssertTrue(store.activity().contains { $0.kind == "review needed" })
        XCTAssertTrue(store.activity().contains { $0.kind == "deleted" })
    }
    func testPauseAfterStagingStopsDeletionAndPreservesRecovery() throws {
        let build = try cache(), plan = try engine.preview(root: project.path)
        var rule = CleanupRule(name: "pause", root: project.path); rule.enabled = true; rule.automatic = true
        var settings = Settings(); settings.paused = false; settings.rules = [rule]; try store.saveSettings(settings)
        let pausing = CleanupEngine(store: store, buildIsActive: { false }, openFiles: { path in
            if path.contains("/quarantine/") { var changed = try self.store.settings(); changed.paused = true; try self.store.saveSettings(changed) }
            return 1
        })
        XCTAssertThrowsError(try pausing.execute(plan, choices: [build.path: .delete], maximumBytes: plan.bytes, authorizedRule: rule))
        let receipt = try XCTUnwrap(engine.receipts().first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: receipt.stored))
        XCTAssertFalse(store.activity().contains { $0.kind == "deleted" })
        try engine.restore(receipt)
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
    }
    func testDuplicateOrUnknownChoicesCannotMutateFilesAndKeysRemainProtected() throws {
        let build = try cache(); var plan = try engine.preview(root: project.path)
        XCTAssertThrowsError(try engine.execute(plan, choices: [project.path: .delete], maximumBytes: plan.bytes))
        plan.candidates += plan.candidates
        XCTAssertThrowsError(try engine.quarantine(plan, maximumBytes: plan.bytes))
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.path))
        try Data("synthetic key fixture".utf8).write(to: build.appendingPathComponent("signing.pem")); try age(build)
        XCTAssertTrue(try engine.preview(root: project.path).candidates.isEmpty)
    }
}
