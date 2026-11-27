# 移动端形态与性能取舍

> 目标：在**越狱设备**上拿到最高性能与最好体验，同时不重复造轮子、不让用户在调试时
> 把设备搞到必须重装。

## 一、结论：原生壳 + 复用上游 Web UI，不重写界面

| 方案 | 性能 | 体验 | 维护成本 | 采用 |
|---|---|---|---|---|
| **原生壳（WKWebView）+ 上游 UI** | 页面渲染在 WebContent 进程，**有 JIT** | 全屏、原生按钮、占位页 | 低（只维护 ~500 行 Swift + 15 KB JS） | ✅ |
| 纯原生重写对话界面 | 最高 | 最好 | **极高**（要重做流式、Markdown、diff、文件树…） | ❌ |
| PWA（添加到主屏） | 好 | 中（仍有 Safari 壳、后台被杀） | 极低 | ✅ 作为兜底 |
| 再套一层 Capacitor/Cordova | 差（多一层桥） | 中 | 中 | ❌ 纯增加体积 |

**关键事实**：iOS 上唯一合法持有 JIT 的用户态进程就是 WebKit 的 WebContent。
把界面放在 WebView 里，等于**免费获得 JIT**——而 CLI 在 jitless 下要付 2–4 倍计算代价。
所以「重界面走 WebView、重计算留在 daemon」是这台设备上性能最优的分工。

## 二、为什么不是"移动客户端 App"而是"壳"

agent 的会话、流式、工具执行都在服务端 daemon 里。壳只需要负责浏览器做不到的四件事：

1. **冷启动占位页**（服务 50–90s 才起来，浏览器只会白屏）
2. **原生重启按钮**（页面 JS 挂了也能点）
3. **崩溃自愈**（`webViewWebContentProcessDidTerminate` → 自动重载）
4. **安全模式**（反复打不开时进诊断面板，而不是让用户重装）

## 三、安全模式（防止"调试到必须重装"）

```
启动 → 加载失败/超时 → 记一次失败（UserDefaults）
     → 10 分钟内连续 2 次失败 → 下次启动直接进安全模式
```

安全模式**不加载网页**，只给一个原生面板：

```
DSH 安全模式
  连续失败：2 次
  ✓ 服务 127.0.0.1:3081 可访问
  ✓ /dsh-purge/status 可用
  ✓ 系统 iOS 16.3

  [ 重新诊断 ] [ 重启服务 ] [ 清空缓存后重试 ] [ 退出安全模式 ]
```

- **重启服务** → `POST /dsh-purge/restart`，3 秒后再诊断
- **清空缓存后重试** → 清 WKWebsiteDataStore + 计数归零，规避坏缓存导致的死循环
- 任何一条路径都不需要重装 deb

## 四、Doctor（诊断）

三层，共用同一套判定标准：

| 层 | 入口 | 检查内容 |
|---|---|---|
| 壳内 | 安全模式面板「重新诊断」 | 3081 可达、purge 端点、系统版本 |
| 命令行 | `dsh --doctor`（CLI 包） | node、入口文件、源码语法、内置 ws、配置语法、令牌、端口、PATH 冲突 |
| HTTP | `GET /dsh-purge/status` | 破甲补丁进度、shim、注入状态 |

## 五、构建不冗余

```
dsh-cli-lingjia（CLI）        dsh-mobile（本仓库）
├── src/*.mjs  客户端逻辑      ├── native/        Swift 壳（唯一可执行体）
├── packaging/  deb（slim）    ├── web/           boot.js / sw.js / control.html / manifest
└── 不含任何 web 资源          ├── packaging/     deb（含 .app）
                              └── 不含任何 CLI 源码
```

- **不复制代码**：mobile 仓库里没有 `src/*.mjs`；CLI 仓库里没有 web 资源
- **不重复构建**：mobile 的 CI 只做一件事——macOS 上 `swiftc` 出 `.app`，再由
  `packaging/build-native-deb.sh` 打一次 deb；不需要再构建前端（复用上游 dist）
- **依赖方向单一**：deb 之间不互相依赖，可单独装、单独升级

## 六、性能清单

| 项 | 做法 |
|---|---|
| 首屏 | 探测到端口立即 `loadRequest`，不加任何中间页 |
| 断线 | 壳内 `waitForServer` 每 1.5s 探测，命中就加载，不做无谓重绘 |
| 缓存 | 默认沿用 WKWebView 的 HTTP 缓存；只在安全模式手动清 |
| JS 注入 | 只注入 `boot.js`（4KB）与 `sw.js`（1.2KB），不注入框架 |
| 内存 | 壳本身 < 10 MB；页面内存由 WebContent 管理，进程被杀自动重载 |
| 后台 | 不申请后台任务（iOS 上会拖慢前台），依赖服务端持续执行 |

## 七、已知差距

| 项 | 状态 |
|---|---|
| macOS 编译（GitHub/Cirrus CI） | 待跑通：Actions 的 macOS runner 长时间排队 |
| 相册选图 / 分享 | 未做（需要额外的上传通道） |
| 原生通知 | 未做（服务端事件 → 推送需要额外通道） |
