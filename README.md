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
| **原生壳 App** | Xcode 编译（本仓库不含二进制） | 最强：原生按钮、后台保活、相册选图 | 见 `docs/NATIVE-SHELL.md` |

前两种**现在就能用**；第三种需要一台装 Xcode 的机器编译，仓库里给了完整 Swift 源码与打包步骤。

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
