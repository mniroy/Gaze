#!/bin/bash
set -e

APP_NAME="Gaze"
DMG_NAME="Gaze.dmg"
APP_BUNDLE="${APP_NAME}.app"

if [ ! -d "$APP_BUNDLE" ]; then
    echo "Error: $APP_BUNDLE not found. Run create_bundle.sh first."
    exit 1
fi

echo "Creating DMG for $APP_NAME..."
rm -f "$DMG_NAME"

# Create a temporary folder for DMG contents
TMP_DIR="dmg_temp"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

echo "Copying App Bundle..."
cp -R "$APP_BUNDLE" "$TMP_DIR/"

echo "Creating Applications Symlink..."
ln -s /Applications "$TMP_DIR/Applications"

echo "Packaging DMG..."
hdiutil create -volname "$APP_NAME" -srcfolder "$TMP_DIR" -ov -format UDZO "$DMG_NAME"

# Cleanup
rm -rf "$TMP_DIR"

echo "--------------------------------"
echo "DMG Created Successfully: $DMG_NAME"
echo "--------------------------------"
