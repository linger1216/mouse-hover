#!/bin/bash
# 递增补丁版本号（末位 +1），并写入 Resources/Info.plist。
# 用法: ./scripts/bump_version.sh [patch|minor|major]  默认 patch
set -euo pipefail
cd "$(dirname "$0")/.."

PART="${1:-patch}"
CURRENT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
IFS='.' read -r MAJOR MINOR PATCH <<< "$CURRENT"
MAJOR="${MAJOR:-0}"
MINOR="${MINOR:-0}"
PATCH="${PATCH:-0}"
case "$PART" in
    major) MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0 ;;
    minor) MINOR=$((MINOR + 1)); PATCH=0 ;;
    patch) PATCH=$((PATCH + 1)) ;;
    *) echo "用法: $0 [patch|minor|major]" >&2; exit 1 ;;
esac
NEW="${MAJOR}.${MINOR}.${PATCH}"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $NEW" Resources/Info.plist
echo "版本号: $CURRENT -> $NEW"
