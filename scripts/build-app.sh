#!/bin/zsh
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/dist/Studi0Disk.app"
APP_VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
SOURCE_REVISION="$(git -C "$ROOT_DIR" rev-parse HEAD)"
swift build --package-path "$ROOT_DIR" -c release
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$ROOT_DIR/.build/release/Studi0Disk" "$APP_DIR/Contents/MacOS/Studi0Disk"
cp "$ROOT_DIR/.build/release/diskctl" "$APP_DIR/Contents/MacOS/diskctl"
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ROOT_DIR/.build/AppIcon.iconset"
xcrun iconutil -c icns "$ROOT_DIR/.build/AppIcon.iconset" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Studi0Disk</string>
<key>CFBundleDisplayName</key><string>Studi0Disk</string>
<key>CFBundleIdentifier</key><string>com.studi0disk.app</string>
<key>CFBundleExecutable</key><string>Studi0Disk</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleShortVersionString</key><string>$APP_VERSION</string>
<key>CFBundleVersion</key><string>1</string>
<key>Studi0DiskSourceRevision</key><string>$SOURCE_REVISION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSDesktopFolderUsageDescription</key><string>Map disk usage in folders you choose.</string>
<key>NSDocumentsFolderUsageDescription</key><string>Map disk usage in folders you choose.</string>
<key>NSDownloadsFolderUsageDescription</key><string>Map disk usage in folders you choose.</string>
</dict></plist>
PLIST
SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP_DIR/Contents/MacOS/diskctl"
codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
echo "Built $APP_DIR"
