# Save workflow

Studi0Disk ships a native macOS app and its bundled diskctl helper. The established local destination is `/Applications/Studi0Disk.app`. The repository has no configured CI deployment, TestFlight route, Store submission, or published GitHub release as of 2026-12-08. A save does not create a public release.

| Level | Checks | Delivery |
| --- | --- | --- |
| Checkpoint | Review complete diff and untracked files for accidents and credentials. | Commit and push main, subject to current branch protection. |
| Fast | `git diff --check`, focused tests, MCP smoke, representative isolated GUI launch. | Commit/push, release build, signed local artifacts and safe Applications install. |
| Full | `python3 scripts/test-cleanup-volumes.py` (includes `swift test` with a disposable mounted volume), `python3 scripts/smoke-mcp.py .build/debug/diskctl`, release-helper smoke, native GUI review; review README, AI tools guide, changelog and accumulated UI changes. | Same local delivery, plus completed review evidence. |

Use `scripts/package-release.sh` to build the release app, ZIP, DMG and SHA-256 manifest. Set `CODESIGN_IDENTITY` to an available Developer ID identity, verify app/helper/DMG signatures and DMG integrity, and check the archive contents and checksums. Public downloads require a separately configured notarization profile; signatures alone are not notarization. The app embeds its product source revision in `Studi0DiskSourceRevision`. Version comes from VERSION; the current package script uses build 1 for each marketing version.

Before installation, identify the running app's state directory and quit gracefully. Preserve a consistent recoverable copy of that directory and the installed bundle outside the checkout. Run `scripts/install-app.sh` with the same signing identity. Verify installed version, signature and executable hashes against the packaged source build.

Use an absolute task-owned `STUDI0DISK_STATE_DIR` for GUI/CLI smoke checks. Normal launches use `~/Library/Application Support/Studi0Disk`. Never point test cleanup at the everyday state directory. Close the isolated instance, then launch normally without the override and verify the original directory identity and representative persisted data against the baseline.

Record completed Full reviews in [release-review.md](release-review.md). There is no separate in-app tour, help bundle, screenshot catalog or marketing site to regenerate. Recheck current GitHub workflows, branch protection and destinations before future saves; this record is not authorization to bypass a new gate.
