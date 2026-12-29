#!/bin/bash
# 生成 Resources/MouseHover.icns（1024 主图 + 10 档尺寸 + icns）
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d "${TMPDIR:-/tmp}/mousehover-icon.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

swiftc scripts/make_icon.swift -o "$WORK/make_icon"
"$WORK/make_icon" "$WORK/icon-1024.png"

ICONSET="$WORK/MouseHover.iconset"
mkdir -p "$ICONSET"
while IFS=: read -r size name; do
    sips -z "$size" "$size" "$WORK/icon-1024.png" --out "$ICONSET/$name" >/dev/null
done <<'SPEC'
16:icon_16x16.png
32:icon_16x16@2x.png
32:icon_32x32.png
64:icon_32x32@2x.png
128:icon_128x128.png
256:icon_128x128@2x.png
256:icon_256x256.png
512:icon_256x256@2x.png
512:icon_512x512.png
1024:icon_512x512@2x.png
SPEC

iconutil -c icns "$ICONSET" -o Resources/MouseHover.icns
echo "已生成: Resources/MouseHover.icns"
