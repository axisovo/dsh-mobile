#!/usr/bin/env bash
# build-native-deb.sh — 把编译好的 DSH.app 打成越狱 deb
#
#   ./packaging/build-native-deb.sh native/build/DSH.app
#
# 产物：dist/com.axisovo.dsh-mobile-native_<ver>_all.deb
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/native/build/DSH.app}"
PKG="com.axisovo.dsh-mobile-native"
[ -d "$APP" ] || { echo "× 找不到 DSH.app：$APP（先跑 native/build.sh 或从 CI 下载）" >&2; exit 1; }
command -v dpkg-deb >/dev/null || { echo "需要 dpkg-deb" >&2; exit 1; }

STAGE="$ROOT/.build/native-deb"
OUT="$ROOT/dist"
rm -rf "$STAGE"; mkdir -p "$STAGE" "$OUT"
cp -a "$ROOT/packaging/native/." "$STAGE/"
mkdir -p "$STAGE/var/jb/Applications"
cp -a "$APP" "$STAGE/var/jb/Applications/"

VER=$(grep -m1 '"version"' "$ROOT/package.json" | sed -e 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')
sed -i '' -e "s/^Version: .*/Version: ${VER}/" "$STAGE/DEBIAN/control" 2>/dev/null || sed -i -e "s/^Version: .*/Version: ${VER}/" "$STAGE/DEBIAN/control"

DEB="$OUT/${PKG}_${VER}_all.deb"
dpkg-deb -b "$STAGE" "$DEB" >/dev/null
echo "▸ 产物 $DEB ($(du -h "$DEB" | cut -f1))"
dpkg-deb -c "$DEB" | awk '{print $3, $6}' | head -12
