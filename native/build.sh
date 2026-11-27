#!/usr/bin/env bash
# build.sh — 不依赖 Xcode 工程，直接用 swiftc 编出 .app
#
#   ./native/build.sh                     # 本机（需 macOS + Xcode CLI 工具）
#   TARGET=arm64-apple-ios15.0 ./native/build.sh
#
# 产物：native/build/DSH.app
# 越狱分发：ldid -S native/ent.plist native/build/DSH.app/DSH
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/build"
APP="$OUT/DSH.app"
TARGET="${TARGET:-arm64-apple-ios15.0}"

command -v xcrun >/dev/null || { echo "需要 macOS + Xcode 命令行工具（xcrun）" >&2; exit 1; }
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"

rm -rf "$APP"
mkdir -p "$APP"

echo "▸ 编译 ($TARGET)"
xcrun --sdk iphoneos swiftc \
  -target "$TARGET" \
  -sdk "$SDK" \
  -O \
  -whole-module-optimization \
  -framework UIKit -framework WebKit \
  "$HERE/Sources/main.swift" \
  -o "$APP/DSH"

cp "$HERE/Info.plist" "$APP/Info.plist"
cp "$HERE/Resources/"* "$APP/" 2>/dev/null || true

echo "▸ 签名（ad-hoc，越狱设备可用）"
if command -v codesign >/dev/null; then
  codesign -f -s - "$APP" >/dev/null 2>&1 || echo "  codesign 跳过"
fi

echo "▸ 完成：$APP"
du -sh "$APP" | sed 's/^/  /'

cat <<'TIP'

安装到越狱设备：
  ldid -S native/ent.plist native/build/DSH.app/DSH     # 需要额外 entitlement 时
  scp -r native/build/DSH.app root@device:/var/jb/Applications/
  ssh root@device 'uicache -p /var/jb/Applications/DSH.app'
TIP
