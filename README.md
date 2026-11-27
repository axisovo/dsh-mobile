# dsh-mobile

![platform](https://img.shields.io/badge/platform-iOS%2016%2B-black?logo=apple)
![jailbreak](https://img.shields.io/badge/jailbreak-RootHide%20rootless-orange)
![pwa](https://img.shields.io/badge/PWA-standalone-blue)
![license](https://img.shields.io/github/license/axisovo/dsh-mobile)

> **功能丰富、图形化的移动客户端。** 卡片式会话、文档预览、轨迹图、插件管理、设置面板——
> 桌面端 web UI 的一切，在 iPhone 上以 App 形态全屏呈现。
>
> **什么时候用它**：躺着看结果、发语音/图片给 agent、翻文档预览、管理插件与技能、随时重启服务。
> **什么时候别用它**：只想快速改一行代码、跑一条命令 —— 那是 [dsh-cli-lingjia](https://github.com/axisovo/dsh-cli-lingjia) 的主场。

## 图形化能力（都是桌面 UI 的完整版）

移动端不是"简化版"，装的是同一套 `dsh-web-frontend`，功能一个不少：

| 能力 | 说明 |
|---|---|
| **卡片式会话** | 消息、思考、工具调用分卡片呈现，可折叠 |
| **文档预览** | 侧边栏文档预览面板（上游 `dsh-client-ui-sidebar-documentpreview`） |
| **轨迹视图** | 会话轨迹 / 重放（`dsh-client-ui-trajectory`） |
| **插件与技能管理** | 面板里直接看 bundle、开关插件、浏览 skills |
| **设置** | 模型、思考深度、权限预设、账号（`dsh-client-ui-settings-*`） |
| **控制台** | 本仓库新增：服务状态 + 破甲补丁进度 + 一键重启 |
| **PWA 全屏** | 独立图标、无地址栏、状态栏透明 |
| **启动占位页** | 冷启动期间显示进度，而不是白屏报错 |

> 这些面板依赖 web 端插件包（约 140 MB）。用 CLI 的人不需要它们，用移动端的人正是为了它们。

## 它解决什么

| 痛点 | 做法 |
|---|---|
| 冷启动 50–90s，打开就是错误页 | `boot.js` 先显示「正在唤醒服务」覆盖层并轮询，服务起来自动进入 |
| Safari 有地址栏、状态栏挡操作 | PWA `display: standalone` + `black-translucent`，或 WebClip 全屏 |
| 软键盘遮住输入框 | `visualViewport` 实时把 `--dsh-vh` / `--dsh-keyboard` 写进 CSS 变量 |
| 服务挂了没法在手机上重启 | `control.html` 控制台：状态 + 重启（调 `/dsh-purge/restart`） |
| 断网/重启期间白屏 | Service Worker 缓存壳页，导航失败时回退到缓存 |

## 三种"变成移动端"的形态（本仓库都给了）

| 形态 | 需要什么 | 体验 | 安装 |
|---|---|---|---|
| **PWA** | 无 | 主屏图标 + 全屏 + 离线壳 | Safari → 分享 → 添加到主屏幕 |
| **WebClip** | 一个 `.mobileconfig` | 独立图标、真全屏、可锁定 token URL | `node tools/make-webclip.mjs` 生成后安装 |
| **原生壳 App** | 本地 Mac / GitHub Actions / Cirrus CI | 最强：原生占位页、原生重启按钮、崩溃自愈 | 见 [native/README.md](native/README.md) |

前两种**现在就能用**；第三种需要一台装 Xcode 的机器编译，仓库里给了完整 Swift 源码与打包步骤。

## 原生壳（可自动编译，不需要你有 Xcode）

`native/` 里是一份**单文件 Swift**（UIKit + WKWebView，约 170 行）加一个不依赖 Xcode 工程的构建脚本：

```
native/
├── Sources/main.swift   占位页 → 探测 127.0.0.1:3081 → loadRequest；原生「重启服务」按钮
├── Info.plist           NSAllowsLocalNetworking / 全屏 / 竖屏 / 深色
├── ent.plist            越狱分发所需 entitlements
├── build.sh             xcrun swiftc 直接编 .app（无需 .xcodeproj）
└── .github/workflows/build-native.yml   push 即自动构建并产出 DSH.app.zip
```

**三种拿到二进制的方式**：

| 方式 | 命令 / 操作 | 说明 |
|---|---|---|
| GitHub Actions（推荐） | push 到 `main`，或手动触发 `build-native` | macOS runner 编译，产物在 Actions 的 artifact 里 |
| 本地 macOS | `./native/build.sh` | 有 Xcode 命令行工具即可 |
| 越狱设备签装 | `ldid -S native/ent.plist DSH.app/DSH` 后 `scp` + `uicache` | 不需要开发者证书 |

原生壳相比 PWA 多出来的能力：

- **原生占位页**：冷启动时显示"正在唤醒服务 12s"，探测到端口再加载网页（不是白屏）
- **原生重启按钮**：直接 `POST /dsh-purge/restart`，与网页无关
- **真全屏**：没有 Safari 的任何 UI，状态栏由 UIKit 控制
- **可扩展**：后续想加相册选图、分享、后台任务，都是原生代码

> 我这边没有 Xcode/Clang，无法在本机编译；CI workflow 已经写好，push 后由 GitHub 的 macOS runner 出包。

## 安装

```bash
# 1) 装移动端外壳到 dsh 的 web 前端目录
./web/install-mobile.sh ~/.dsh/node_modules/@deepseek-ai/dsh-web-frontend/dist

# 2) 重启服务
curl -X POST http://127.0.0.1:3081/dsh-purge/restart -H 'content-type: application/json' -d '{"reason":"mobile"}'

# 3) 手机上打开 http://127.0.0.1:3081/ → 分享 → 添加到主屏幕
```

想要带 token 的独立图标（不用每次认证）：

```bash
node tools/make-webclip.mjs \
  --url 'http://127.0.0.1:3081/?token=<launch-token>' \
  --name DSH --out dist/DSH.mobileconfig
```

生成的 `.mobileconfig` 用 AirDrop / 邮件发到手机，`设置` 里安装即可。

## 控制台

装好后访问 `/control.html`（或把它也加到主屏）：

```
DSH 控制台
  服务        ● 在线
  破甲插件    v1.8.0
  补丁        74/79

[ 打开 DSH ]
[ 重启服务 ]      ← 走 /dsh-purge/restart，轮询到恢复再提示
```

## 文件结构

```
web/
├── manifest.webmanifest   PWA 清单（standalone + maskable 图标）
├── boot.js                启动壳：唤醒轮询 / SW 注册 / 软键盘视口
├── sw.js                  离线壳缓存
├── control.html           控制台（状态 + 重启）
├── icons/                 192 / 512 / maskable / apple-touch
└── install-mobile.sh      安装到 dsh 前端目录并注入 meta
tools/
└── make-webclip.mjs       生成 .mobileconfig
docs/
└── NATIVE-SHELL.md        原生壳 App 的源码与构建步骤（需 Xcode）
```

## 前置条件

- 一台跑着 `dsh web` 的设备（本机 3081）
- iOS 16+（用到 `visualViewport`、`display_override`）
- 重启按钮依赖宿主安装 `dsh-purge`（没有也能用，只是按钮提示「需要 purge 插件」）

## License

MIT
