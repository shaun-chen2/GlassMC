#!/usr/bin/env bash
# 把 Linux 二进制打成 AppImage（依赖 appimagetool，缺失时自动下载到 /tmp）
# 用法：bash Scripts/make-appimage.sh [二进制路径]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="${1:-$ROOT/src-tauri/target/release/glassmc}"
VERSION="$(grep -m1 '^version' "$ROOT/src-tauri/Cargo.toml" | sed 's/.*"\(.*\)".*/\1/')"
ARCH="${ARCH:-x86_64}"
OUT="$ROOT/build/linux"
APPDIR="$OUT/GlassMC.AppDir"
TOOL="${APPIMAGETOOL:-/tmp/appimagetool-$ARCH.AppImage}"

[ -x "$BIN" ] || { echo "找不到可执行文件：$BIN" >&2; exit 1; }

rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" \
         "$APPDIR/usr/share/icons/hicolor/512x512/apps"

install -m 755 "$BIN" "$APPDIR/usr/bin/glassmc"
install -m 644 "$ROOT/src-tauri/icons/icon.png" "$APPDIR/glassmc.png"
install -m 644 "$ROOT/src-tauri/icons/icon.png" "$APPDIR/usr/share/icons/hicolor/512x512/apps/glassmc.png"

cat > "$APPDIR/glassmc.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=GlassMC
Exec=glassmc
Icon=glassmc
Terminal=false
Categories=Game;
DESKTOP
cp "$APPDIR/glassmc.desktop" "$APPDIR/usr/share/applications/glassmc.desktop"

cat > "$APPDIR/AppRun" <<'RUN'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
exec "$HERE/usr/bin/glassmc" "$@"
RUN
chmod 755 "$APPDIR/AppRun"

if [ ! -x "$TOOL" ]; then
  URL="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-$ARCH.AppImage"
  echo "下载 appimagetool：$URL"
  curl -L --fail --retry 3 -o "$TOOL" "$URL"
  chmod +x "$TOOL"
fi

ARCH="$ARCH" "$TOOL" --appimage-extract-and-run --no-appstream "$APPDIR" \
  "$OUT/GlassMC_${VERSION}_${ARCH}.AppImage"

echo "AppImage: $OUT/GlassMC_${VERSION}_${ARCH}.AppImage"
