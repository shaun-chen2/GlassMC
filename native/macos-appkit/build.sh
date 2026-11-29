#!/usr/bin/env bash
# 构建 AppKit 原生版（Intel）。默认交叉编译 x86_64；传 --host 可编译当前架构用于本机预览。
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd ../.. && pwd)"
ARCH="x86_64"
[[ "${1:-}" == "--host" ]] && ARCH="$(uname -m)"
APP="build/GlassMC.app"
CORE="$ROOT/src-tauri/target/debug/glassmc"
VERSION="$(python3 -c 'import json;print(json.load(open("../../src-tauri/tauri.conf.json"))["version"])')"

if [[ ! -x "$CORE" ]]; then
  ( cd "$ROOT/src-tauri" && cargo build --locked )
fi

echo "==> 编译 AppKit ($ARCH)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -target "$ARCH-apple-macosx12.0" -O \
  -o "$APP/Contents/MacOS/GlassMC" \
  ../macos-common/Sources/*.swift Sources/*.swift \
  -framework AppKit -framework Foundation

cp Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist" >/dev/null
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$APP/Contents/Info.plist" >/dev/null
cp "$ROOT/src-tauri/icons/icon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$CORE" "$APP/Contents/Resources/glassmc-core"
chmod +x "$APP/Contents/MacOS/GlassMC" "$APP/Contents/Resources/glassmc-core"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "完成：$APP"
