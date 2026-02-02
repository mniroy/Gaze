#!/bin/bash
set -e

APP_NAME="Gaze"
BINARY_SOURCE_NAME="MenuBarScrcpy"
BUILD_DIR=".build/release"
APP_BUNDLE="$APP_NAME.app"

echo "Building Release..."
swift build -c release

echo "Creating Bundle structure..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

echo "Copying binary..."
# Rename binary to match App Name
cp "$BUILD_DIR/$BINARY_SOURCE_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

echo "Creating Info.plist..."
cat <<EOF > "$APP_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.royyan.Gaze</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF


# Bundle Dependencies (scrcpy, adb, libs)
# Ensure script is executable
chmod +x scripts/bundle_libs.py
echo "Bundling dependencies..."
python3 scripts/bundle_libs.py

echo "Signing app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "App Bundle created at $APP_BUNDLE"
echo "To run: open $APP_BUNDLE"
