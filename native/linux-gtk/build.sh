#!/usr/bin/env bash
# 构建 Linux GTK4 原生版。需要 gtk4 + json-glib 开发包。
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd ../.. && pwd)"
OUT="build/GlassMC-linux"
CORE="$ROOT/src-tauri/target/release/glassmc"

if [[ ! -x "$CORE" ]]; then
  ( cd "$ROOT/src-tauri" && cargo build --release --locked )
fi

rm -rf "$OUT"
mkdir -p "$OUT"
cc -O2 -Wall -Wextra -o "$OUT/GlassMC" main.c \
  $(pkg-config --cflags --libs gtk4 json-glib-1.0 gio-unix-2.0)
cp "$CORE" "$OUT/glassmc-core"
chmod +x "$OUT/GlassMC" "$OUT/glassmc-core"
cp "$ROOT/src-tauri/icons/icon.png" "$OUT/glassmc.png"
cat > "$OUT/glassmc.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=GlassMC
Comment=Native GTK4 Minecraft launcher
Exec=GlassMC
Icon=glassmc
Categories=Game;
Terminal=false
DESKTOP
echo "完成：$OUT"
