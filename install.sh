#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$SCRIPT_DIR"
BUILD_DIR="$PROJECT_DIR/.build/release"
APP_NAME="AGPotion.app"
USER_APPS="$HOME/Applications"
TARGET_APP="$USER_APPS/$APP_NAME"

echo "🔨 Building AGPotion (Release)..."
cd "$PROJECT_DIR"
swift build -c release

echo "📦 Assembling $APP_NAME bundle..."
BUNDLE_DIR="$PROJECT_DIR/$APP_NAME"
CONTENTS_DIR="$BUNDLE_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$BUNDLE_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Copy binary
cp "$BUILD_DIR/AGPotion" "$MACOS_DIR/AGPotion"
chmod +x "$MACOS_DIR/AGPotion"

# Create Info.plist with LSUIElement=true (accessory/menu bar agent app)
cat << 'EOF' > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>AGPotion</string>
    <key>CFBundleIdentifier</key>
    <string>com.norbert.AGPotion</string>
    <key>CFBundleName</key>
    <string>AGPotion</string>
    <key>CFBundleDisplayName</key>
    <string>AGPotion</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Ad-hoc sign locally
echo "🔏 Ad-hoc signing $APP_NAME..."
codesign --force --deep -s - "$BUNDLE_DIR" 2>/dev/null || true

# Install to ~/Applications
mkdir -p "$USER_APPS"
echo "📂 Installing to $TARGET_APP..."
# Quit existing instance if running
pkill -x "AGPotion" 2>/dev/null || true
sleep 0.5
rm -rf "$TARGET_APP"
cp -R "$BUNDLE_DIR" "$TARGET_APP"

echo "🚀 Opening $TARGET_APP..."
open "$TARGET_APP"

echo "✅ AGPotion successfully installed and launched!"
