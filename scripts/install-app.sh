#!/bin/zsh
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT_DIR/scripts/build-app.sh"
if pgrep -x Studi0Disk >/dev/null; then
  echo 'Quit Studi0Disk before replacing its installed bundle.' >&2
  exit 1
fi
ditto "$ROOT_DIR/dist/Studi0Disk.app" /Applications/Studi0Disk.app
codesign --verify --deep --strict /Applications/Studi0Disk.app
echo 'Installed /Applications/Studi0Disk.app'
