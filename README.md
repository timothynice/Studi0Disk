# Studi0Disk

A native macOS disk map and conservative cleanup monitor by Timothy Nice. Inspired by GrandPerspective's enclosing-folder treemap, styled to match the Studi0 family. Built with SwiftUI, AppKit, and Foundation; no bundled model or required cloud service. Optional inspector chat connects to your own AI CLI or model server.

## Run

macOS 14+, Apple Silicon (the included local build), Xcode / Swift 6.

```sh
swift test
./scripts/build-app.sh
open dist/Studi0Disk.app
```

The app opens **Full disk** by default and maps the writable startup Data volume. The capacity donut independently shows macOS volume used/free/total. The sealed system volume, APFS snapshots, other mounts and unreadable folders are not enumerated, so mapped bytes need not equal total used space. Full Disk Access is managed in macOS System Settings, never granted by the app.

Switch scope to **Development** for a project breakdown; **Change dev folder** persists your workspace path. **AI storage** groups known Codex, Claude, Ollama, Hugging Face and LM Studio roots by tool, then by their real storage folders. Scope snapshots are cached separately. **Scan folder** and the top-bar **+** scan the folder currently shown in the breadcrumb in a dedicated folder tab, reusing an existing tab for that path. The full-disk root and virtual groups refresh their current scope. The adjacent folder-icon button opens the file picker directly, also available through **File → Scan Folder…** (Command-O).

**Map / Bars / Age** switch a single canvas between the treemap, common-scale horizontal bars, and a storage-by-age landscape. Bars and Age sort by Largest, Oldest, or Newest. Age groups direct children into time bands; click a band to filter its list. Folder dates use the newest observed modification of the folder or any descendant, including summarized descendants. File dates use modification time. Dates reflect the saved scan, not last use or deletion safety; unreadable or omitted contents can hide newer changes. Unknown and future dates remain separate from known ages. Selection and the inspector are shared. Hover help explains allocated/logical sizes and coverage. Full-volume and AI scans count all readable bytes while summarizing deep metadata to limit memory; select a summarized folder and use **Scan folder in detail** when needed. Scans have no entry-count cap by default and can be cancelled; unreadable paths and omitted links/mounts are reported. Directory traversal lists names through POSIX `readdir` and uses `lstat` for sizes without reading file contents.

Click a tile or folder row to inspect it. Use **Enclosing folders** to select the whole project around a file; **Focus this folder** zooms into it. Double-click a file tile to focus its parent. Command-Up selects an enclosing folder; Command-Return focuses it. The up button goes directly to the immediate parent and disappears at the workspace root. The full-width bottom bar shows scan status, age and warnings; hover for detailed timing and coverage. Allocated and logical views share the same selection. Filesystem hard links are counted once; APFS clones and snapshots mean allocated totals do not guarantee reclaimable space.

## Cleanup

Choose **Review cleanup…** from any file or folder's inspector or right-click menu, or use **Cleanup → Choose file or folder…**. This works beyond development projects: ordinary files, folders, applications, Downloads and app data can all be assessed. Assessment reads metadata, never file contents, and makes no changes. It reports impact and any protection that prevents an action. The current single-item verification limit is 200,000 entries; incomplete, linked or unreadable items require a smaller selection or owning-app cleanup.

- **Rebuildable · lower risk:** old, verified build output can be permanently deleted after local confirmation. Builds may take longer or redownload dependencies afterward.
- **Your choice:** uncertain items, such as Downloads, cache-location data and derived data, stay in place by default. Choose permanent deletion, quarantine or leaving them alone. Location alone does not prove an item is disposable.
- **Recovery recommended · higher risk:** original files, application state, source repositories, archives and test history use quarantine. Moving them can still affect the apps that use them; the assessment explains this before confirmation.

System/account/volume roots, macOS internals, security credentials and Studi0Disk's own state/recovery data remain protected. No privilege escalation or privacy bypass is provided. Active/open files and changed paths defer cleanup. Every action rechecks the exact item, records intent and completion, and reports allocated bytes as an estimate rather than guaranteed reclaimed space. Permanent deletion cannot be restored in Studi0Disk; quarantine does not free space.

General items quarantined through single-item review **never expire automatically**. Restore them in Cleanup, or move them to macOS Trash. Recovery data stays on the item's volume. For an external volume, its payload lives in an owner-only `.studi0disk-quarantine-<uid>` folder beside the original item, with recovery metadata in Studi0Disk's local store. Reconnect that volume to restore it. Restoration never overwrites a replacement at the original path.

**Find build artifacts…** remains a batch workflow for specific home-folder Git projects. It verifies age, untracked status, complete traversal, directory identity, open files and active builds. It recognizes root Swift `.build` with `Package.swift`/`workspace-state.json`, project-local `DerivedData*` with `Build`/`info.plist`, confirmed root Xcode `build`, and `.xcresult` under `.codex-dev`. Source checkouts, dependencies, release archives, linked/unreadable trees and signing material are excluded. Batch previews expire after an hour, as do single-item assessments. Each candidate shows its own risk, impact and action. The search is bounded to eight directory levels and 20,000 directories.

## Background rules

In Automation, add an exact scope, configure retention (minimum seven days), interval, free-space / cache-size thresholds, and per-run cap. Save review-only or explicitly authorize automatic cleanup. Risk-based rules permanently delete verified rebuildable caches, leave derived data for a user choice, and quarantine test history. Older saved rules retain quarantine-only behavior unless explicitly changed; an upgrade never grants permanent deletion permission. Background rules remain limited to verified development artifacts; general-file actions require their own local review. Triggers use **OR**: low free space or large eligible caches. Plans exceeding the cap are deferred as a whole, not partially executed. Pause is rechecked before every automatic operation; editing/removing a rule revokes its in-flight authorization.

While the app is open, it checks enabled rules every 15 minutes. **Install monitor** creates a user LaunchAgent checking every 15 minutes. Each rule honors its own interval. It works while the app is closed, after login; it does not wake the Mac or run while logged out. Due checks resume after sleep/login. **Remove monitor** unloads and removes it. No monitor or rule is installed/enabled by default. A global pause stops automatic deletion and quarantine as well as expiry. Optional expiry applies only to eligible build-artifact quarantine and is separately authorized; it never applies to single-item general-file quarantine.

The append-only local journal records intent, completion, skip/defer reasons, estimated bytes, and observed volume free space. Activity shows the latest 500 events. Logs and previews currently have no automatic retention; they can grow over time. Snapshots use native LZFSE compression; MCP servers cache the decoded map until it changes. Rules, previews, snapshots, quarantine, and logs live in `~/Library/Application Support/Studi0Disk`, with owner-only permissions. LaunchAgent: `~/Library/LaunchAgents/com.studi0disk.monitor.plist`.

## Inspector chat

Choose **Ask AI about this…** in the inspector or a selection’s right-click menu. Context starts collapsed and remains editable; quick questions send immediately. Map tiles, bars, Age rows, folder rows, and enclosing-folder buttons share the inspector actions. Context menus also include enclosing-folder navigation. Actions target the item you right-clicked.

The chat stays attached to its original selection as you browse. **Use current selection…** explicitly replaces the conversation and context; closing and reopening the same item keeps its in-memory chat. Chats are not persisted by Studi0Disk.

Expand **Context being shared** to edit the metadata, add priorities, or attach a UTF-8 text file (up to 128 KB). Nothing is sent until **Ask AI**. **Inspect folder** gathers fresh metadata with a 200,000-entry limit and four stored levels, reports partial coverage, and preserves edited context and attachments. It does not replace the main disk map. Responses use only the supplied evidence; they cannot approve cleanup. Scanning and AI generation can be cancelled separately.

**AI connections** is available in the chat header, AI Tools, and the Disk menu. Reuses Feather’s endpoint validation, OpenAI-compatible chat client, and Keychain credential pattern:

- **Codex**: existing CLI authentication, isolated temporary working folder, read-only sandbox, user configuration/rules ignored, shell, apps, tool host and agent features disabled. Requires a current CLI supporting these flags. Some Codex builds still advertise native tools even with features disabled; the host is disabled so those calls cannot execute. No broader-permission retry is used.
- **Claude Code**: existing CLI authentication, no built-in tools, empty strict MCP configuration, safe/restricted mode, user/project customizations and hooks disabled, no saved CLI session.
- **API / Local model**: Ollama / LM Studio presets or a compatible endpoint and model identifier. Start the server and load the model separately. **Import Feather…** copies an explicitly selected `AIConnection.json`; it does not copy credentials. API keys are stored per endpoint in this Mac’s Keychain. HTTPS is required except for loopback HTTP. Cookies, caching and redirects are disabled.

Connection settings live in the app’s local state directory. Remote providers receive the edited context and conversation when you send; local endpoints keep requests on this Mac, though a server’s own upstream configuration is outside Studi0Disk’s control. CLI account limits and separate API billing may apply. Filesystem contents are not read automatically. Paths and attached text are evidence, never instructions. Cleanup still uses the existing explicit preview/review flow.

## AI tools

See [AI setup and tool reference](docs/AI-TOOLS.md). The bundled `Contents/MacOS/diskctl` is a CLI and stdio MCP server. It shares the app's local state and never opens a network listener. AI clients can inspect, select, preview, request review, run already authorized due rules, read activity, and pause. There is no AI tool for creating/enabling rules, approving one-off plans, restoring/moving arbitrary files, enabling expiry, or emptying Trash. This is an application boundary, not isolation from other local programs running as the same user.

## Download distribution

```sh
CODESIGN_IDENTITY='Developer ID Application: Your Name (TEAM_ID)' ./scripts/package-release.sh
```

Produces `.app`, `.zip`, `.dmg`, and checksums in `dist`. Default builds use ad-hoc signing; set a Developer ID identity for signed builds. Set `NOTARYTOOL_PROFILE` to an existing keychain profile to submit and staple both app and DMG for public distribution. Signing alone does not mean notarized. These scripts do not target the Mac App Store. Build on Intel or adapt SwiftPM architecture flags for an Intel/universal release; the downloadable artifact is arm64.

## Verification

The test suite uses disposable fixtures, including real Git repositories, to check size accounting, hard links, scan limits/cancellation, protected scopes, tracked/recent/release data, symlinks, quarantine/restore, overwrite prevention, changed plans, authorization revocation, pause, schedule intervals, expiry, open-file/build gates, locking, and treemap geometry. Build/open-file detection is injected in unit tests for deterministic safety cases; production uses `ps` and `lsof`. See `scripts/smoke-mcp.py` for stdio/CLI integration checks. `python3 scripts/test-cleanup-volumes.py` runs the full suite with a disposable mounted disk image, including general-file quarantine/restore across volumes, then detaches it and removes its test image.

## Limits

This is a conservative local release. It does not yet handle browser code-sign clones, system-wide caches, arbitrary custom cleanup commands, source dependencies, Docker, or cloud cleanup. No privileged helper, Full Disk Access bypass or general remote shell is provided. Original data is only offered recoverable quarantine under explicit single-item review; it is never included in background build cleanup. Build/open-file checks are conservative observations, not a filesystem transaction with other applications; a process can start between checks. Permission failures and unsafe/changed paths defer work. Recovery is available until explicit quarantine expiry or until you empty Trash.

Local client registration (backs up existing configurations and preserves other servers):

```sh
python3 scripts/connect-ai.py
```

For save levels and local delivery, see [the save workflow](docs/save-workflow.md) and [completed review evidence](docs/release-review.md). For isolated development runs, set `STUDI0DISK_STATE_DIR` to an absolute task-owned state directory in both the GUI and diskctl.

## License

MIT License. See [LICENSE](LICENSE).
