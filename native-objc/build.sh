#!/bin/sh
# build.sh — 在越狱设备上直接用 clang 编出 DSH.app（不需要 Mac / CI）
#
#   ./native-objc/build.sh
#
# 依赖：clang + ld64 + ldid + /usr/share/SDKs/iPhoneOS.sdk
# 产物：native-objc/DSH.app
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
SDK="${SDK:-/usr/share/SDKs/iPhoneOS.sdk}"
APP="$HERE/DSH.app"

[ -d "$SDK" ] || { echo "找不到 iOS SDK：$SDK" >&2; exit 1; }
command -v clang >/dev/null || { echo "需要 clang" >&2; exit 1; }

rm -rf "$APP"; mkdir -p "$APP"

echo "▸ 编译（arm64 / iOS 15.0）"
clang -target arm64-apple-ios15.0 -isysroot "$SDK" \
  -fobjc-arc -O2 \
  -framework UIKit -framework WebKit -framework Foundation -framework CoreGraphics \
  -o "$APP/DSH" "$HERE/DSHShell.m"

cp "$ROOT/native/Info.plist" "$APP/Info.plist"
cp "$ROOT/native/Resources/doctor.checks.json" "$APP/" 2>/dev/null || true
cp "$ROOT/web/icons/icon-512.png" "$APP/Icon-512.png" 2>/dev/null \
  || cp "$ROOT/web/icons/icon-192.png" "$APP/Icon-512.png" 2>/dev/null || true
printf 'APPL????' > "$APP/PkgInfo"

echo "▸ 签名"
if [ -f "$ROOT/native/ent.plist" ] && command -v ldid >/dev/null; then
  ldid -S"$ROOT/native/ent.plist" "$APP/DSH"
else
  ldid -S "$APP/DSH" 2>/dev/null || echo "  ldid 缺失，跳过签名"
fi

echo "▸ 产物 $APP"
du -sh "$APP"
