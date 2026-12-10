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

## Fast — 2026-12-09 — 0.6.0 (1)

Product source: ea104af. Delivered the Age replacement for Orbit, dates and size/date sorting in Bars, collapsed AI context, immediate quick-question sending, and uniform toolbar background to `/Applications/Studi0Disk.app`. The app and bundled helper executable hashes and embedded source revision match the release build. Developer ID signatures and hardened runtime, ZIP extraction/signature/executable comparison, DMG signature/integrity, and SHA-256 manifest passed. Signed arm64 ZIP/DMG packages are local in `dist`; no notarization, public release, mobile delivery, or deployment was performed.

Fast validation: complete tracked/untracked review and credential-pattern check, whitespace/shell guards, 17 focused storage/age/chat tests, and debug/release MCP smoke (11 tools each) passed. Implementation GUI review used an isolated fixture and loopback AI endpoint to verify filters, sorting, context collapse on reopening, row menus, toolbar appearance, and immediate quick-question requests including date context. The installed release also passed an isolated GUI launch, Age controls, and collapsed chat context. No everyday data was sent during smoke testing. Disposable test app/data and endpoints were cleaned up.

The running app used the default state directory without an environment override. Native UI access to the old process timed out; Timothy quit it before backup and installation. Consistent state and previous bundle backups remain under `~/Library/Application Support/Studi0Disk Backups`. All 20 persisted file hashes matched after installation and isolated smoke, before the normal relaunch. The ordinary installed launch restored the saved workspace and tabs (674.79 GB, 7,846,729 files) with no state override. Original directory identity and all durable scope/settings files remained intact; startup may replace only the active `scan.lzfse` with the unchanged Full disk scope cache. The prior active snapshot remains recoverable in the backup.

Deferred at Fast scope: full suite and accumulated editorial documentation/help/tour/screenshot/marketing review. Focused README and AI tools updates are included; the prior Full review baseline remains unchanged.
