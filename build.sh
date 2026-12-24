#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="MD2File"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"
BUILD_TMP="$ROOT_DIR/.build"

# Build mode: universal (default: arm64 + x86_64) or native
ARCH_MODE="${1:-universal}"
VERSION="${VERSION:-1.2}"
BUILD_NUMBER="${BUILD_NUMBER:-3}"

rm -rf "$APP_BUNDLE" "$BUILD_TMP"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$BUILD_TMP"

echo "1/4 Generating app icon..."
swift "$ROOT_DIR/scripts/make_icon.swift" "$RESOURCES_DIR/AppIcon.icns"

echo "2/4 Compiling native Swift app ($ARCH_MODE)..."
if [[ "$ARCH_MODE" == "universal" ]]; then
  swiftc -O \
    -target arm64-apple-macosx13.0 \
    -framework Cocoa \
    -framework WebKit \
    -framework UniformTypeIdentifiers \
    "$ROOT_DIR/src/main.swift" \
    -o "$BUILD_TMP/${APP_NAME}_arm64"

  swiftc -O \
    -target x86_64-apple-macosx13.0 \
    -framework Cocoa \
    -framework WebKit \
    -framework UniformTypeIdentifiers \
    "$ROOT_DIR/src/main.swift" \
    -o "$BUILD_TMP/${APP_NAME}_x86_64"

  lipo -create \
    "$BUILD_TMP/${APP_NAME}_arm64" \
    "$BUILD_TMP/${APP_NAME}_x86_64" \
    -output "$MACOS_DIR/$APP_NAME"
else
  swiftc -O \
    -framework Cocoa \
    -framework WebKit \
    -framework UniformTypeIdentifiers \
    "$ROOT_DIR/src/main.swift" \
    -o "$MACOS_DIR/$APP_NAME"
fi

echo "3/4 Copying resources and Info.plist..."
cp "$ROOT_DIR/src/index.html" "$RESOURCES_DIR/index.html"

cat > "$CONTENTS/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>uk</string>
  <key>CFBundleExecutable</key>
  <string>MD2File</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>local.md2file.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>MD2File</string>
  <key>CFBundleDisplayName</key>
  <string>MD2File</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeExtensions</key>
      <array>
        <string>md</string>
        <string>markdown</string>
      </array>
      <key>CFBundleTypeName</key>
      <string>Markdown Document</string>
      <key>CFBundleTypeRole</key>
      <string>Editor</string>
    </dict>
  </array>
</dict>
</plist>
EOF

echo "4/4 Ad-hoc signing bundle..."
codesign --force --deep --sign - "$APP_BUNDLE"
rm -rf "$BUILD_TMP"

echo "Done: $APP_BUNDLE"
file "$MACOS_DIR/$APP_NAME"
