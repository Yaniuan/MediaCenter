#!/bin/bash
set -e
cd "$(dirname "$0")/.."

echo "🏗️  Building MediaCenter..."
swift build -c debug 2>&1

echo ""
echo "📦 Creating .app bundle..."
BIN_PATH=$(swift build -c debug --show-bin-path 2>/dev/null)
APP_DIR="$BIN_PATH/MediaCenter.app"

mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH/MediaCenter" "$APP_DIR/Contents/MacOS/MediaCenter"
chmod +x "$APP_DIR/Contents/MacOS/MediaCenter"

cat > "$APP_DIR/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>MediaCenter</string>
    <key>CFBundleIdentifier</key>
    <string>com.yikr.mediacenter</string>
    <key>CFBundleName</key>
    <string>MediaCenter</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "✅ Build complete: $APP_DIR"
echo "🚀 Launching..."
open "$APP_DIR"
