# 原生客户端（DSH.app）

单文件 Swift（UIKit + WKWebView），不依赖 `.xcodeproj`，用 `swiftc` 直接出 `.app`。

## 它做了什么

| 能力 | 实现 |
|---|---|
| 启动占位页 | 探测 `127.0.0.1:3081`，显示「正在唤醒服务… 12s」，通了才加载网页 |
| 原生导航栏 | 标题 + 左侧状态徽标（启动中 / 在线 / 重启中 / 离线） |
| 原生重启 | 右上角按钮 → `POST /dsh-purge/restart`，随后重新探测 |
| 崩溃自愈 | `webViewWebContentProcessDidTerminate` → 0.8s 后自动重载 |
| 加载失败重试 | 回到探测循环，不把错误页甩给用户 |
| 安全区 / 键盘 | 交给 UIKit，网页只做微调 |

> 会话、流式渲染、Markdown、diff 全部由 dsh 的 web 前端负责——原生层只做浏览器做不到的部分。

## 三条拿到 `.app` 的路

### 1. 有 Mac（最快，1 条命令）

```bash
git clone https://github.com/axisovo/dsh-mobile
cd dsh-mobile
./native/build.sh          # 需要 Xcode 命令行工具：xcode-select --install
# 产物：native/build/DSH.app
```

### 2. GitHub Actions

push 到 `main` 或手动触发 `build-native`，产物在 Actions 的 `DSH.app` artifact。
（macOS runner 在中国区账号上经常长时间排队，见下文）

### 3. Cirrus CI（开源仓库免费 macOS）

1. 在 GitHub 给仓库安装 Cirrus CI App
2. push 任意提交
3. 构建完成后在 Cirrus 页面下载 `DSH.app.zip`

配置已在仓库根目录 `.cirrus.yml`，无需改动。

## 装到设备（越狱）

```bash
# 打包成 deb
./packaging/build-native-deb.sh native/build/DSH.app
# → dist/com.axisovo.dsh-mobile-native_<ver>_all.deb

# 安装（postinst 会 ldid 重签 + uicache 刷新主屏）
dpkg -i dist/com.axisovo.dsh-mobile-native_*_all.deb
```

或者手动：

```bash
scp -r native/build/DSH.app root@device:/var/jb/Applications/
ssh root@device 'ldid -S native/ent.plist /var/jb/Applications/DSH.app/DSH; uicache -p /var/jb/Applications/DSH.app'
```

## 为什么有时构建不出来

- **GitHub Actions 的 macOS runner 排队**：免费账号的 macOS 机时常排十几分钟到几小时，实测连续 5 次 `queued`
- **本机没有 Xcode/Clang**：iOS 编译必须要 Apple 的 SDK，越狱设备上装不了
- 因此：要么用第 1 条（自己的 Mac），要么用第 3 条（Cirrus 的免费 macOS）

## 文件

```
native/
├── Sources/main.swift   客户端（约 300 行）
├── Info.plist           全屏 / 深色 / 允许本地网络 / 图标
├── ent.plist            越狱签名 entitlements
├── Resources/Icon-512.png
└── build.sh             swiftc 构建脚本
```
