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
curl -fsSL -H "User-Agent: MouseHover-Install" "$API" -o "$TMP_DIR/release.json"

VERSION="$(plutil -extract tag_name raw -o - "$TMP_DIR/release.json")"
DOWNLOAD_URL="$(plutil -extract assets.0.browser_download_url raw -o - "$TMP_DIR/release.json")"
if [ -z "$DOWNLOAD_URL" ] || [ "$DOWNLOAD_URL" = "null" ]; then
    echo "未找到可下载的 DMG 资产" >&2
    exit 1
fi

echo "正在下载 MouseHover ${VERSION}..."
curl -fsSL "$DOWNLOAD_URL" -o "$TMP_DIR/MouseHover.dmg"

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
