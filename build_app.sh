#!/bin/bash
set -e
cd "$(dirname "$0")"

echo "Building MediaCenter..."
swift build -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker /tmp/MediaCenter-Info.plist

echo "Creating .app bundle..."
APP_DIR=".build/debug/MediaCenter.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp .build/debug/MediaCenter "$APP_DIR/Contents/MacOS/MediaCenter"
cp /tmp/MediaCenter-Info.plist "$APP_DIR/Contents/Info.plist"
cp Resources/default_sources.json "$APP_DIR/Contents/Resources/" 2>/dev/null || true
cp Resources/list.m3u "$APP_DIR/Contents/Resources/" 2>/dev/null || true
codesign -s - -f --deep "$APP_DIR" 2>/dev/null

echo "Launching..."
open "$APP_DIR"
echo "Done!"
