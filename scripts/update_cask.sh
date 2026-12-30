#!/bin/bash
# 根据已打包的 DMG 更新 Casks/mousehover.rb 的版本与 sha256。
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)}"
DMG="build/MouseHover-${VERSION}.dmg"
if [ ! -f "$DMG" ]; then
    echo "未找到 $DMG，请先执行: ./scripts/package_dmg.sh $VERSION" >&2
    exit 1
fi
SHA="$(shasum -a 256 "$DMG" | awk '{print $1}')"
python3 - "$VERSION" "$SHA" <<'PY'
import re, sys
from pathlib import Path
version, sha = sys.argv[1], sys.argv[2]
path = Path("Casks/mousehover.rb")
text = path.read_text()
text = re.sub(r'version "[^"]+"', f'version "{version}"', text, count=1)
text = re.sub(r'sha256 "[^"]+"', f'sha256 "{sha}"', text, count=1)
path.write_text(text)
PY
echo "已更新 Casks/mousehover.rb: $VERSION / $SHA"
