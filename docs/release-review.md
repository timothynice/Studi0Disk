# Full review evidence

## 0.4.0 — 2026-12-08

This is the first recorded Full review. It covers the complete accumulated batch since e8ebb6e: inspector chat and provider isolation, shared selection actions, direct parent navigation, full-width status bar, and scan-current-folder tabs.

- Reviewed README, AI tools guide, changelog and save workflow against the implementation. Corrected the external tools table to include all 11 MCP tools. There is no separate help bundle, tour, screenshot catalog or marketing deployment.
- `swift test`: 27 XCTest cases and five Swift Testing cases passed. `scripts/smoke-mcp.py .build/debug/diskctl`: all 11 tools, lifecycle, scan/inspect/select, cleanup preview/review, pause, journal, malformed input, CLI and EOF shutdown passed using disposable fixtures.
- During implementation, native UI checks covered map/bar/orbit and folder-row actions, editable inspector context and settings presentation, local-model multi-turn replies, Codex and Claude CLI connections, cancellation and direct parent navigation through to the root. Provider restriction probes used disposable evidence; Codex's disabled tool host blocked a write attempt and Claude exposed no tools.
- Full-save artifact, installation and original-state continuity evidence will be recorded after delivery verification.
