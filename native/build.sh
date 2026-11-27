#!/usr/bin/env bash
# build.sh — 用 swiftc 直接编出 DSH.app（不依赖 .xcodeproj）
#
#   ./native/build.sh                      # 需 macOS + Xcode 命令行工具
#   TARGET=arm64-apple-ios15.0 ./native/build.sh
#
# 产物：native/build/DSH.app
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/build"
APP="$OUT/DSH.app"
TARGET="${TARGET:-arm64-apple-ios15.0}"

command -v xcrun >/dev/null || { echo "需要 macOS + Xcode 命令行工具" >&2; exit 1; }
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"

rm -rf "$APP"; mkdir -p "$APP"

echo "▸ 编译 ($TARGET)"
xcrun --sdk iphoneos swiftc \
  -target "$TARGET" -sdk "$SDK" \
  -O -whole-module-optimization \
  -framework UIKit -framework WebKit \
  "$HERE/Sources/main.swift" \
  -o "$APP/DSH"

cp "$HERE/Info.plist" "$APP/Info.plist"
cp "$HERE/Resources/"* "$APP/" 2>/dev/null || true

# 有 PkgInfo 更贴近真机行为
printf 'APPL????' > "$APP/PkgInfo"

echo "▸ 签名"
if command -v codesign >/dev/null; then
  codesign -f -s - --timestamp=none "$APP" >/dev/null 2>&1 && echo "  ad-hoc 签名完成" || echo "  codesign 跳过（越狱机可用 ldid 重签）"
fi

echo "▸ 产物：$APP"
ls -la "$APP" | sed 's/^/  /'
du -sh "$APP" | sed 's/^/  总计 /'
