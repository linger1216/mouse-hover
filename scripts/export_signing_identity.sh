#!/bin/bash
# 把本地代码签名身份导出为 base64，用于 GitHub Actions Secrets，保证 CI 构建与本地版本签名一致。
#
# 推荐做法：
#   1. 打开「钥匙串访问」→ 我的证书 → 导出 "MouseHover Local Signing" 为 .p12，设置密码
#   2. 运行: ./scripts/export_signing_identity.sh <路径.p12> <导出密码>
# 或直接运行（尝试用 security export 导出登录钥匙串中的全部身份，可能需要授权）：
#   ./scripts/export_signing_identity.sh
#
# 然后在 GitHub 仓库 Secrets 中设置：
#   MOUSEHOVER_P12_BASE64 = 输出的 base64
#   MOUSEHOVER_P12_PASSWORD = 导出 .p12 时设置的密码
set -euo pipefail

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mousehover-export.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ $# -ge 1 ]; then
    P12="$1"
    PASSWORD="${2:-}"
    if [ ! -f "$P12" ]; then
        echo "找不到文件: $P12" >&2
        exit 1
    fi
    : "${PASSWORD:=}"
    base64 < "$P12" | tr -d '\n'
    echo
    echo "# 请设置:" >&2
    echo "#   gh secret set MOUSEHOVER_P12_BASE64 --repo linger1216/mouse-hover < <(上一条输出)" >&2
    echo "#   gh secret set MOUSEHOVER_P12_PASSWORD --repo linger1216/mouse-hover" >&2
    exit 0
fi

KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
OUT="$TMP_DIR/identity.p12"
PASS="mousehover-export-$(date +%s)"
echo "尝试从钥匙串导出全部签名身份（可能弹出钥匙串授权）..." >&2
if timeout 30 security export -k "$KEYCHAIN" -t identities -f pkcs12 -P "$PASS" -o "$OUT" >/dev/null 2>&1 && [ -s "$OUT" ]; then
    base64 < "$OUT" | tr -d '\n'
    echo
    echo "# 导出密码: $PASS（请用此值设置 MOUSEHOVER_P12_PASSWORD）" >&2
else
    echo "自动导出失败（可能被系统拒绝或包含多个身份）。请用「钥匙串访问」手动导出 MouseHover Local Signing 为 .p12 后重试：" >&2
    echo "  $0 <路径.p12> <导出密码>" >&2
    exit 1
fi
