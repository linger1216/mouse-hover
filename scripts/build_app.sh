#!/bin/bash
# 构建 MouseHover.app（使用稳定本地证书签名，重建后无需重新授权）
set -euo pipefail
cd "$(dirname "$0")/.."

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG="${1:-release}"
SIGN_IDENTITY="${MOUSEHOVER_SIGN_IDENTITY:-MouseHover Local Signing}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
PD_MODULE_DIR="/Library/Developer/CommandLineTools/usr/lib/swift/pm/ManifestAPI/PackageDescription.swiftmodule"
BUILD_LOG="$(mktemp "${TMPDIR:-/tmp}/mousehover-build.XXXXXX")"
trap 'rm -f "$BUILD_LOG"' EXIT
BUILD_ARGS=()
if [ -n "${MOUSEHOVER_ARCH:-}" ]; then
    BUILD_ARGS=(--arch "$MOUSEHOVER_ARCH")
elif [ "${MOUSEHOVER_UNIVERSAL:-1}" = "1" ]; then
    BUILD_ARGS=(--arch arm64 --arch x86_64)
fi

# 仅安装 Command Line Tools 的机器上，若 PackageDescription 模块残留旧版
# .private.swiftinterface，SwiftPM 编译清单会链接失败；自动准备一份清理后的模块副本。
prepare_manifest_fix() {
    [ -d "$PD_MODULE_DIR" ] || return 1
    local fix_dir="${TMPDIR:-/tmp}/mousehover-swiftpm-fix"
    mkdir -p "$fix_dir"
    rm -rf "$fix_dir/PackageDescription.swiftmodule"
    cp -R "$PD_MODULE_DIR" "$fix_dir/PackageDescription.swiftmodule"
    rm -f "$fix_dir/PackageDescription.swiftmodule/"*.private.swiftinterface
    cat > "$fix_dir/swiftc-manifest-wrapper.sh" <<'EOF'
#!/bin/bash
exec /Library/Developer/CommandLineTools/usr/bin/swiftc -I "$(dirname "$0")" "$@"
EOF
    chmod +x "$fix_dir/swiftc-manifest-wrapper.sh"
    printf '%s' "$fix_dir/swiftc-manifest-wrapper.sh"
}

perform_build() {
    swift build -c "$CONFIG" "${BUILD_ARGS[@]}"
}

build_with_retry() {
    if perform_build >"$BUILD_LOG" 2>&1; then
        return 0
    fi
    if grep -q "PackageDescription.Package.__allocating_init" "$BUILD_LOG" && WRAPPER="$(prepare_manifest_fix)"; then
        export SWIFT_EXEC_MANIFEST="$WRAPPER"
        if perform_build; then
            return 0
        fi
    fi
    return 1
}

if ! build_with_retry; then
    if [ "${#BUILD_ARGS[@]}" -gt 0 ]; then
        echo "警告: 通用二进制构建失败，回退到本机架构" >&2
        BUILD_ARGS=()
        if ! build_with_retry; then
            cat "$BUILD_LOG" >&2
            exit 1
        fi
    else
        cat "$BUILD_LOG" >&2
        exit 1
    fi
fi

BIN_DIR="$(swift build -c "$CONFIG" "${BUILD_ARGS[@]}" --show-bin-path)"
APP="build/MouseHover.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/MouseHover" "$APP/Contents/MacOS/MouseHover"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/MouseHover.icns "$APP/Contents/Resources/MouseHover.icns"
VERSION="${MOUSEHOVER_VERSION:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)}"
BUILD_NUMBER="${MOUSEHOVER_BUILD_NUMBER:-$(date +%Y%m%d.%H%M)}"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Contents/Info.plist"

identity_available() {
    security find-identity -p codesigning 2>/dev/null | grep -Fq "$SIGN_IDENTITY"
}

if ! identity_available && [ "$SIGN_IDENTITY" = "MouseHover Local Signing" ]; then
    "$SCRIPT_DIR/setup_signing_identity.sh" "$SIGN_IDENTITY" || true
fi

if identity_available; then
    if [[ "$SIGN_IDENTITY" == "Developer ID Application"* ]]; then
        codesign --force --sign "$SIGN_IDENTITY" --identifier com.mousehover.app \
            --options runtime --timestamp "$APP"
        echo "已用 Developer ID 签名（hardened runtime + timestamp）: $SIGN_IDENTITY"
    else
        codesign --force --sign "$SIGN_IDENTITY" --identifier com.mousehover.app "$APP"
        echo "已用稳定本地证书签名: $SIGN_IDENTITY"
    fi
else
    codesign --force --sign - "$APP"
    echo "警告: 未找到稳定签名证书，退回 ad-hoc 签名（重建后需重新授权）"
fi

echo "已生成: $APP (版本 $VERSION, 构建 $BUILD_NUMBER)"
if command -v lipo >/dev/null 2>&1; then
    echo "架构: $(lipo -archs "$APP/Contents/MacOS/MouseHover" 2>/dev/null || echo unknown)"
fi

# 同步部署到 /Applications，确保授权条目指向的路径始终是最新构建
if [ "${MOUSEHOVER_SKIP_INSTALL:-0}" = "1" ]; then
    echo "跳过部署到 /Applications"
elif [ -w /Applications ]; then
    rm -rf /Applications/MouseHover.app
    ditto "$APP" /Applications/MouseHover.app
    echo "已部署: /Applications/MouseHover.app"
else
    echo "提示: /Applications 不可写，请手动将 $APP 复制到 /Applications"
fi
