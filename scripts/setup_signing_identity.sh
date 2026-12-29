#!/bin/bash
# 创建并导入本地自签名代码签名证书，使重建后的 App 保持稳定的 TCC designated requirement。
set -euo pipefail

IDENTITY="${1:-MouseHover Local Signing}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$IDENTITY" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "签名证书已存在: $IDENTITY"
    exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mousehover-signing.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/openssl.cnf" <<EOF
[req]
distinguished_name=dn
x509_extensions=v3
prompt=no
[dn]
CN=$IDENTITY
[v3]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
EOF

openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout "$TMP_DIR/key.pem" \
    -out "$TMP_DIR/cert.pem" \
    -days 3650 \
    -config "$TMP_DIR/openssl.cnf" 2>/dev/null

openssl pkcs12 -export \
    -certpbe PBE-SHA1-3DES \
    -keypbe PBE-SHA1-3DES \
    -macalg sha1 \
    -out "$TMP_DIR/id.p12" \
    -inkey "$TMP_DIR/key.pem" \
    -in "$TMP_DIR/cert.pem" \
    -passout pass:mousehover \
    -name "$IDENTITY"

security import "$TMP_DIR/id.p12" \
    -k "$KEYCHAIN" \
    -P "mousehover" \
    -T /usr/bin/codesign >/dev/null

echo "已创建并导入本地签名证书: $IDENTITY"
