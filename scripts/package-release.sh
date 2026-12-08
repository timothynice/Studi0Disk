#!/bin/zsh
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT_DIR/scripts/build-app.sh"
APP_VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
APP_DIR="$ROOT_DIR/dist/Studi0Disk.app"
# Set NOTARYTOOL_PROFILE to an existing keychain profile for public distribution.
if [[ -n "${NOTARYTOOL_PROFILE:-}" ]]; then
  ditto -c -k --keepParent "$APP_DIR" "$ROOT_DIR/dist/notary-upload.zip"
  xcrun notarytool submit "$ROOT_DIR/dist/notary-upload.zip" --keychain-profile "$NOTARYTOOL_PROFILE" --wait
  xcrun stapler staple "$APP_DIR"
  rm "$ROOT_DIR/dist/notary-upload.zip"
fi
ditto -c -k --keepParent "$APP_DIR" "$ROOT_DIR/dist/Studi0Disk-$APP_VERSION.zip"
STAGING_DIR="$(mktemp -d -t studi0disk-release)"
trap 'rm -rf "$STAGING_DIR"' EXIT
cp -R "$APP_DIR" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"
hdiutil create -volname Studi0Disk -srcfolder "$STAGING_DIR" -ov -format UDZO "$ROOT_DIR/dist/Studi0Disk-$APP_VERSION.dmg"
if [[ -n "${CODESIGN_IDENTITY:-}" && "$CODESIGN_IDENTITY" != "-" ]]; then
  codesign --force --sign "$CODESIGN_IDENTITY" "$ROOT_DIR/dist/Studi0Disk-$APP_VERSION.dmg"
fi
if [[ -n "${NOTARYTOOL_PROFILE:-}" ]]; then
  xcrun notarytool submit "$ROOT_DIR/dist/Studi0Disk-$APP_VERSION.dmg" --keychain-profile "$NOTARYTOOL_PROFILE" --wait
  xcrun stapler staple "$ROOT_DIR/dist/Studi0Disk-$APP_VERSION.dmg"
fi
shasum -a 256 "$ROOT_DIR/dist/Studi0Disk-$APP_VERSION.zip" "$ROOT_DIR/dist/Studi0Disk-$APP_VERSION.dmg" > "$ROOT_DIR/dist/SHA256SUMS.txt"
echo "Packaged download artifacts in $ROOT_DIR/dist"
