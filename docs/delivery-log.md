# Local delivery log

## Fast — 2026-12-09 — 0.5.0 (1)

Product source: a34775b. Delivered the macOS arm64 app and bundled diskctl to `/Applications/Studi0Disk.app` using the existing installer. The embedded product revision and installed executable hashes match the release build. App/helper signatures verify under hardened runtime with Timothy Nice's Developer ID. ZIP extraction/signature and executable comparison, DMG signature/integrity, SHA-256 checksums, and release-helper MCP smoke passed. Signed local packages are in `dist`; no notarization submission or public release was performed.

Fast checks: complete tracked/untracked batch and credential-pattern review, whitespace and shell guards, 16 focused cleanup regression tests, all 11 debug/release MCP tools, and an isolated installed-app GUI launch. The GUI showed ordinary-file risk, impact, quarantine choices and the no-expiry explanation. No cleanup was executed against everyday data.

The app was closed before backup and replacement. A consistent copy of its state and previous bundle remains under `~/Library/Application Support/Studi0Disk Backups`. After the disposable smoke instance exited, an ordinary installed launch without a state override restored the original workspace. The original directory identity and all 18 persisted file hashes matched the baseline. Task-owned smoke data was removed.

Deferred at Fast scope: a fresh full-suite run and full editorial review of documentation/help/tours/screenshots/marketing. The prior Full review in `release-review.md` remains unchanged; this delivery does not advance that freshness baseline. Documentation and changelog edits from implementation are included in the saved batch.

## Fast — 2026-12-09 — 0.5.1 (1)

Product source: b7b9c2b. Delivered the stacked scan-progress rows, “Reading file sizes” title, and larger fading searchlight to `/Applications/Studi0Disk.app`. App and helper executable hashes and embedded revision match the committed release build. Developer ID app/helper/DMG signatures, ZIP extraction and executable comparison, DMG integrity, SHA-256 manifest, and debug/release MCP smoke (11 tools each) passed. Signed ZIP/DMG packages remain local in `dist`; no notarization or public release was performed.

Fast validation: full batch review, whitespace/shell guards, 12 focused storage/workspace/scan tests, a rendered loading-layout review, and an isolated installed-app GUI launch passed. The disposable fixture/state was removed after graceful exit. The app was already closed before consistent state and bundle backups under `~/Library/Application Support/Studi0Disk Backups`. All 19 persisted files matched before everyday relaunch. A normal installed launch without a state override restored the everyday workspace (674.79 GB, 7,846,729 files). Original state directory identity and 18 file hashes remained unchanged; startup activated Full disk by copying its unchanged scope cache to `scan.lzfse`, as designed. The previous active snapshot remains recoverable in the backup.

Deferred: full test suite and accumulated editorial documentation/help/tour/screenshot/marketing review. The prior Full review baseline remains unchanged.
