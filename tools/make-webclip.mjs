#!/usr/bin/env node
// make-webclip.mjs — 生成 iOS WebClip 描述文件（.mobileconfig）
//
// 装到设备后主屏出现图标，点开即全屏打开 DSH，没有 Safari 地址栏。
//   node tools/make-webclip.mjs                       # 默认 http://127.0.0.1:3081/
//   node tools/make-webclip.mjs --url http://127.0.0.1:3081/?token=xxx --name DSH
//   node tools/make-webclip.mjs --icon web/icons/icon-512.png --out dist/DSH.mobileconfig
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const flag = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};

const URL_ = flag("url", "http://127.0.0.1:3081/");
const NAME = flag("name", "DSH");
const ICON = path.resolve(ROOT, flag("icon", "web/icons/icon-512.png"));
const OUT = path.resolve(ROOT, flag("out", "dist/DSH.mobileconfig"));
const FULLSCREEN = flag("fullscreen", "true") === "true";

if (!fs.existsSync(ICON)) {
  process.stderr.write(`图标不存在：${ICON}\n`);
  process.exit(1);
}

const icon = fs.readFileSync(ICON).toString("base64");
const uuid = () => crypto.randomUUID().toUpperCase();
const payloadId = uuid();

const profile = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>PayloadContent</key>
  <array>
    <dict>
      <key>PayloadType</key><string>com.apple.webClip.managed</string>
      <key>PayloadIdentifier</key><string>com.axisovo.dsh.webclip.${payloadId}.payload</string>
      <key>PayloadUUID</key><string>${payloadId}</string>
      <key>PayloadVersion</key><integer>1</integer>
      <key>PayloadDisplayName</key><string>${NAME}</string>
      <key>URL</key><string>${URL_.replace(/&/g, "&amp;")}</string>
      <key>Label</key><string>${NAME}</string>
      <key>FullScreen</key><${FULLSCREEN ? "true" : "false"}/>
      ${fs.existsSync(ICON) ? `<key>Icon</key><data>${icon}</data>` : ""}
      <key>IsRemovable</key><true/>
      <key>Precomposed</key><true/>
    </dict>
  </array>
  <key>PayloadDisplayName</key><string>${NAME} WebClip</string>
  <key>PayloadIdentifier</key><string>com.axisovo.dsh.webclip.${uuid()}</string>
  <key>PayloadUUID</key><string>${uuid()}</string>
  <key>PayloadType</key><string>Configuration</string>
  <key>PayloadVersion</key><integer>1</integer>
  <key>PayloadOrganization</key><string>axisovo</string>
</dict>
</plist>
`;

fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, profile);
process.stdout.write(`WebClip 已生成：${OUT}\n`);
process.stdout.write(`  URL: ${URL_}\n  名称: ${NAME}\n  全屏: ${FULLSCREEN}\n`);
process.stdout.write(`\n装到设备：\n  open ${OUT}          # macOS\ 或 AirDrop / 邮件发到手机，用「设置」安装\n`);
