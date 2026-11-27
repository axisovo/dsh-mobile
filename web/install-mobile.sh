#!/usr/bin/env bash
# install-mobile.sh — 把移动端外壳装进 dsh 的 web 前端目录
#
#   ./web/install-mobile.sh /path/to/dsh-web-frontend/dist
#
# 做三件事：
#   1. 落地 manifest / sw.js / boot.js / control.html / icons
#   2. 在 index.html 里补 PWA 与 iOS 全屏所需的 meta，并注入 boot.js
#   3. 给出 WebClip 生成与安装提示
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DIST="${1:-${DSH_DIST:-}}"
[ -n "$DIST" ] || { echo "用法：$0 <dsh-web-frontend/dist 路径>" >&2; exit 1; }
[ -d "$DIST" ] || { echo "× 目录不存在：$DIST" >&2; exit 1; }

echo "▸ 安装移动端外壳 → $DIST"
mkdir -p "$DIST/icons"
cp "$HERE/manifest.webmanifest" "$DIST/manifest.webmanifest"
cp "$HERE/sw.js" "$DIST/sw.js"
cp "$HERE/boot.js" "$DIST/boot.js"
cp "$HERE/control.html" "$DIST/control.html"
cp "$HERE"/icons/*.png "$DIST/icons/" 2>/dev/null || true

IDX="$DIST/index.html"
[ -f "$IDX" ] || { echo "× 找不到 index.html" >&2; exit 1; }
cp "$IDX" "$IDX.bak-mobile" 2>/dev/null || true

python3 - "$IDX" <<'PY'
import re, sys, pathlib
p = pathlib.Path(sys.argv[1])
html = p.read_text(encoding="utf-8")

wants = [
    ('<meta name="apple-mobile-web-app-capable" content="yes">', r'apple-mobile-web-app-capable'),
    ('<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">', r'apple-mobile-web-app-status-bar-style'),
    ('<meta name="mobile-web-app-capable" content="yes">', r'mobile-web-app-capable'),
    ('<link rel="manifest" href="./manifest.webmanifest">', r'rel="manifest"'),
    ('<script defer src="./boot.js"></script>', r'src="./boot.js"'),
]
inject = [tag for tag, pat in wants if not re.search(pat, html)]
if inject:
    block = "\n    " + "\n    ".join(inject)
    html = html.replace("</head>", block + "\n  </head>", 1)
    p.write_text(html, encoding="utf-8")
    print(f"  注入 {len(inject)} 项")
else:
    print("  已是最新，无需注入")
PY

echo "  ✓ manifest / sw / boot / control / icons"
echo ""
echo "▸ 下一步"
echo "  1) 重启 dsh web（页面上的「⟳ 重启」或 /purge restart）"
echo "  2) Safari 打开 http://127.0.0.1:3081/ → 分享 → 添加到主屏幕（PWA，全屏无地址栏）"
echo "  3) 想要更像 App，生成 WebClip 后安装："
echo "       node tools/make-webclip.mjs --url 'http://127.0.0.1:3081/?token=<token>' --out dist/DSH.mobileconfig"
