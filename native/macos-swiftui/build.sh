#!/usr/bin/env bash
# 构建 SwiftUI 原生版（Apple Silicon）。需要先有 src-tauri/target/debug/glassmc。
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd ../.. && pwd)"
APP="build/GlassMC.app"
CORE="$ROOT/src-tauri/target/debug/glassmc"
VERSION="$(python3 -c 'import json;print(json.load(open("../../src-tauri/tauri.conf.json"))["version"])')"

if [[ ! -x "$CORE" ]]; then
  echo "==> 编译 Rust 核心"
  ( cd "$ROOT/src-tauri" && cargo build --locked )
fi

echo "==> 编译 SwiftUI"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -target arm64-apple-macosx14.0 -O \
  -o "$APP/Contents/MacOS/GlassMC" ../macos-common/Sources/*.swift Sources/*.swift \
  -framework SwiftUI -framework AppKit -framework Combine

cp Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist" >/dev/null
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$APP/Contents/Info.plist" >/dev/null
cp "$ROOT/src-tauri/icons/icon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$CORE" "$APP/Contents/Resources/glassmc-core"
chmod +x "$APP/Contents/MacOS/GlassMC" "$APP/Contents/Resources/glassmc-core"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "完成：$APP"
