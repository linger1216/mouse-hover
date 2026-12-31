#!/bin/bash
# 打包 MouseHover.dmg。
# 对外分发需要 Apple Developer Program 的 "Developer ID Application" 证书 + 公证：
#   MOUSEHOVER_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
#   NOTARY_PROFILE="mousehover-notary" ./scripts/package_dmg.sh
# 未设置 NOTARY_PROFILE 或使用本地证书时，生成的 DMG 仅适合本机/内部测试。
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${MOUSEHOVER_SIGN_IDENTITY:-MouseHover Local Signing}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
APP="build/MouseHover.app"
VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)}"
ARCH="${MOUSEHOVER_ARCH:-}"
if [ -n "$ARCH" ]; then
    DMG="build/MouseHover-${VERSION}-${ARCH}.dmg"
else
    DMG="build/MouseHover-${VERSION}.dmg"
fi
IS_DEVELOPER_ID=0
if [[ "$IDENTITY" == "Developer ID Application"* ]]; then
    IS_DEVELOPER_ID=1
fi

MOUSEHOVER_SIGN_IDENTITY="$IDENTITY" MOUSEHOVER_SKIP_INSTALL=1 MOUSEHOVER_VERSION="$VERSION" MOUSEHOVER_ARCH="$ARCH" ./scripts/build_app.sh release

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/mousehover-dmg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

ditto "$APP" "$STAGE/MouseHover.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
RW_DMG="$(mktemp "${TMPDIR:-/tmp}/mousehover-rw.XXXXXX.dmg")"
trap 'rm -rf "$STAGE" "$RW_DMG"' EXIT
hdiutil create -volname "MouseHover" -srcfolder "$STAGE" -ov -format UDRW "$RW_DMG" >/dev/null
MOUNT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mousehover-mount.XXXXXX")"
if hdiutil attach "$RW_DMG" -nobrowse -readwrite -mountpoint "$MOUNT_DIR" >/dev/null 2>&1; then
    cp Resources/MouseHover.icns "$MOUNT_DIR/.VolumeIcon.icns" 2>/dev/null || true
    SetFile -a C "$MOUNT_DIR" 2>/dev/null || true
    hdiutil detach "$MOUNT_DIR" >/dev/null 2>&1 || true
fi
rmdir "$MOUNT_DIR" 2>/dev/null || true
hdiutil convert "$RW_DMG" -format UDZO -o "$DMG" >/dev/null
rm -f "$RW_DMG"

if [ "$IS_DEVELOPER_ID" = "1" ]; then
    codesign --force --sign "$IDENTITY" --timestamp --identifier com.mousehover.app "$DMG"
else
    codesign --force --sign "$IDENTITY" --identifier com.mousehover.app "$DMG" 2>/dev/null || true
fi

if [ "$IS_DEVELOPER_ID" = "1" ] && [ -n "$NOTARY_PROFILE" ]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
    echo "已完成签名 + 公证 + 装订(staple)"
elif [ "$IS_DEVELOPER_ID" = "1" ]; then
    echo "警告: 已用 Developer ID 签名，但未设置 NOTARY_PROFILE，未提交 Apple 公证；他人下载仍会被 Gatekeeper 拦截"
else
    echo "警告: 当前使用本地自签名证书打包，仅适合本机/内部测试；他人 Mac 会被 Gatekeeper 拦截，需要右键打开或到系统设置中允许"
fi

hdiutil verify "$DMG" >/dev/null
shasum -a 256 "$DMG"
echo "已生成: $DMG"
