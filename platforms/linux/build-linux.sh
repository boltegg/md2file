#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
VERSION="${VERSION:-1.2}"
ARCH="${ARCH:-amd64}"
OUT_DIR="$ROOT_DIR/dist-linux"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/md2file"

echo "Compiling MD2File for Linux..."
WEBKIT_PKG="webkit2gtk-4.1"
if ! pkg-config --exists "$WEBKIT_PKG"; then
  WEBKIT_PKG="webkit2gtk-4.0"
fi

gcc -O2 -Wall -Wextra \
  "$ROOT_DIR/platforms/linux/main.c" \
  -o "$OUT_DIR/md2file/md2file" \
  $(pkg-config --cflags --libs gtk+-3.0 "$WEBKIT_PKG" json-glib-1.0)

cp "$ROOT_DIR/src/index.html" "$OUT_DIR/md2file/index.html"
cp "$ROOT_DIR/platforms/linux/md2file.desktop" "$OUT_DIR/md2file/md2file.desktop"
cp "$ROOT_DIR/platforms/linux/md2file.svg" "$OUT_DIR/md2file/md2file.svg"

# Create portable .tar.gz
tar -czf "$OUT_DIR/MD2File-${VERSION}-linux-x64.tar.gz" -C "$OUT_DIR" md2file

# Create .deb package
DEB_ROOT="$OUT_DIR/deb-pkg"
mkdir -p \
  "$DEB_ROOT/DEBIAN" \
  "$DEB_ROOT/usr/bin" \
  "$DEB_ROOT/usr/share/md2file" \
  "$DEB_ROOT/usr/share/applications" \
  "$DEB_ROOT/usr/share/icons/hicolor/scalable/apps"

cp "$OUT_DIR/md2file/md2file" "$DEB_ROOT/usr/bin/md2file"
chmod 0755 "$DEB_ROOT/usr/bin/md2file"
cp "$ROOT_DIR/src/index.html" "$DEB_ROOT/usr/share/md2file/index.html"
cp "$ROOT_DIR/platforms/linux/md2file.desktop" "$DEB_ROOT/usr/share/applications/md2file.desktop"
cp "$ROOT_DIR/platforms/linux/md2file.svg" "$DEB_ROOT/usr/share/icons/hicolor/scalable/apps/md2file.svg"

if [[ "$WEBKIT_PKG" == "webkit2gtk-4.1" ]]; then
  WEBKIT_DEP="libwebkit2gtk-4.1-0"
else
  WEBKIT_DEP="libwebkit2gtk-4.0-37"
fi

cat > "$DEB_ROOT/DEBIAN/control" << EOF
Package: md2file
Version: ${VERSION}
Section: editors
Priority: optional
Architecture: ${ARCH}
Depends: libgtk-3-0, ${WEBKIT_DEP}, libjson-glib-1.0-0
Maintainer: MD2File <noreply@github.com>
Description: Markdown editor with one-click Copy as .md File
 Lightweight desktop Markdown editor where you paste formatted text or Markdown
 and copy it to the system clipboard as a real .md file attachment.
EOF

dpkg-deb --build "$DEB_ROOT" "$OUT_DIR/MD2File-${VERSION}-linux-${ARCH}.deb"
echo "Built Linux artifacts in $OUT_DIR"
ls -lh "$OUT_DIR"/*.tar.gz "$OUT_DIR"/*.deb
