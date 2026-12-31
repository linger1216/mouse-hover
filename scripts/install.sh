#!/bin/bash
# MouseHover 一键安装：下载 GitHub 最新 Release，安装到 /Applications 并启动。
set -euo pipefail

REPO="linger1216/mouse-hover"
API="https://api.github.com/repos/${REPO}/releases/latest"
INSTALL_DIR="${MOUSEHOVER_INSTALL_DIR:-/Applications}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mousehover-install.XXXXXX")"
MOUNT_DIR="$TMP_DIR/mnt"

cleanup() {
    hdiutil detach "$MOUNT_DIR" -quiet >/dev/null 2>&1 || true
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "正在获取 MouseHover 最新版本..."
curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 20 -H "User-Agent: MouseHover-Install" "$API" -o "$TMP_DIR/release.json"

VERSION="$(plutil -extract tag_name raw -o - "$TMP_DIR/release.json")"
HOST_ARCH="$(uname -m)"
DOWNLOAD_URL="$(osascript -l JavaScript -e '
function run(argv) {
    ObjC.import("Foundation");
    const data = $.NSData.dataWithContentsOfFile(argv[0]);
    const json = JSON.parse($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js);
    const arch = argv[1];
    const dmgs = (json.assets || []).filter(a => a.name.toLowerCase().endsWith(".dmg"));
    const universal = dmgs.find(a => !/-(arm64|x86_64)\.dmg$/i.test(a.name));
    const matched = dmgs.find(a => a.name.toLowerCase().includes("-" + arch + ".dmg"));
    const pick = universal || matched || dmgs[0];
    return pick ? pick.browser_download_url : "";
}
' "$TMP_DIR/release.json" "$HOST_ARCH" 2>/dev/null || true)"
if [ -z "$DOWNLOAD_URL" ]; then
    echo "未找到可下载的 DMG 资产" >&2
    exit 1
fi

echo "正在下载 MouseHover ${VERSION}..."
curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 20 "$DOWNLOAD_URL" -o "$TMP_DIR/MouseHover.dmg"

mkdir -p "$MOUNT_DIR"
hdiutil attach "$TMP_DIR/MouseHover.dmg" -nobrowse -readonly -mountpoint "$MOUNT_DIR" >/dev/null

if [ ! -d "$MOUNT_DIR/MouseHover.app" ]; then
    echo "DMG 中未找到 MouseHover.app" >&2
    exit 1
fi

if [ -d "${INSTALL_DIR}/MouseHover.app" ]; then
    rm -rf "${INSTALL_DIR}/MouseHover.app"
fi
ditto "$MOUNT_DIR/MouseHover.app" "${INSTALL_DIR}/MouseHover.app"
xattr -dr com.apple.quarantine "${INSTALL_DIR}/MouseHover.app" 2>/dev/null || true

echo "已安装 MouseHover ${VERSION} 到 ${INSTALL_DIR}/MouseHover.app"
if [ "${MOUSEHOVER_NO_OPEN:-0}" != "1" ]; then
    open "${INSTALL_DIR}/MouseHover.app"
fi
