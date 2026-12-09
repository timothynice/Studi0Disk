# Changelog

## Unreleased

- Assess any selected file or folder for cleanup impact, including ordinary data, app state and Downloads. Explain protected paths and incomplete verification.
- Recommend immediate permanent deletion for verified rebuildable output, explicit choices for uncertain items, and quarantine for original data/history. Require exact-item local confirmation and fresh metadata checks.
- Keep general-item quarantine out of automatic cache expiry; preserve same-volume recovery on external disks. Existing rules retain their original quarantine-only authorization until explicitly changed.
- Replace redundant folder menus with a direct picker button and use thinner, rounded selection underlines.

## 0.4.0 — 2026-12-08

- Ask about a file or folder from the inspector using Codex, Claude Code, or an OpenAI-compatible local or remote model. Edit evidence and priorities, attach text, and inspect fresh metadata before sending. Reuse Feather connection settings through explicit import.
- Keep investigation read-only: no cleanup authorization from chat, no model filesystem tools, and no automatic file-content sharing.
- Use the inspector actions from right-click menus on map tiles, bars, orbit segments, folder rows, and enclosing folders.
- Navigate directly to the immediate parent with the up button; hide it at the workspace root.
- Scan the currently viewed folder into a reusable folder tab; choose a different folder through the adjacent picker menu.
- Extend the quieter status bar across the entire window. Keep scan status, relative age, and warnings visible, with detailed scan metadata in hover help.
- Support `STUDI0DISK_STATE_DIR` in the GUI as well as diskctl for isolated development and smoke checks.
