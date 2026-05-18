#!/bin/bash
set -e
cd "$(dirname "$0")/.."

echo "🏗️  Building MediaCenter..."

# Add VLCKit support if available
HAS_VLCKIT=false
if [ -d "/Applications/VLC.app" ]; then
    HAS_VLCKIT=true
    echo "📦 VLC.app found — VLCKit integration available"
else
    echo "⚠️  VLC.app not found — building without VLCKit integration"
    echo "   Install instructions: brew install --cask vlc"
fi

# Build
swift build -c debug 2>&1

echo ""
echo "✅ Build complete!"

# Find and launch
BUILD_PATH=$(swift build -c debug --show-bin-path 2>/dev/null)
if [ -f "$BUILD_PATH/MediaCenter" ]; then
    echo "🚀 Launching MediaCenter..."
    "$BUILD_PATH/MediaCenter" &
else
    echo "⚠️  Binary not found at expected path: $BUILD_PATH"
    ls -la "$BUILD_PATH/" 2>/dev/null
fi
