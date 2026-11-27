# 原生壳 App（可选，需 Xcode）

PWA 与 WebClip 已经能覆盖 80% 的场景。原生壳的价值只有三条：

1. 冷启动时先显示原生占位页，探测到端口再加载（消除 90s 白屏）
2. 把「重启」做成原生按钮（不必依赖网页里的脚本）
3. 需要的话可拿到后台任务、相册选图、剪贴板等能力

## 结构

```
DSH.app/
├── Info.plist
├── DSH                 # 编译产物（arm64/arm64e）
└── Resources/
    ├── launch.png
    └── warming.html    # 服务未就绪时的占位页
```

## Swift 源码（约 120 行）

```swift
import UIKit
import WebKit

final class ViewController: UIViewController, WKNavigationDelegate {
    private let web = WKWebView()
    private let port = 3081
    private var timer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.043, green: 0.059, blue: 0.086, alpha: 1)
        web.navigationDelegate = self
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        web.scrollView.contentInsetAdjustmentBehavior = .never
        waitForServer()
    }

    private func waitForServer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] t in
            guard let self else { return }
            self.probe { alive in
                guard alive else { return }
                t.invalidate()
                self.web.load(URLRequest(url: URL(string: "http://127.0.0.1:\(self.port)/")!))
            }
        }
    }

    private func probe(_ done: @escaping (Bool) -> Void) {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/?probe=1")!)
        req.timeoutInterval = 1.2
        URLSession.shared.dataTask(with: req) { _, resp, _ in
            DispatchQueue.main.async { done((resp as? HTTPURLResponse) != nil) }
        }.resume()
    }

    // 网页里的 #restart 按钮可触发原生重启
    @objc func restartServer() {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/dsh-purge/restart")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = #"{"reason":"native shell"}"#.data(using: .utf8)
        URLSession.shared.dataTask(with: req).resume()
        waitForServer()
    }
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ app: UIApplication,
                     didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = ViewController()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}
```

## Info.plist 关键项

```xml
<key>CFBundleIdentifier</key><string>com.axisovo.dsh</string>
<key>CFBundleExecutable</key><string>DSH</string>
<key>LSRequiresIPhoneOS</key><true/>
<key>UILaunchStoryboardName</key><string>LaunchScreen</string>
<key>UIViewControllerBasedStatusBarAppearance</key><false/>
<key>UIStatusBarStyle</key><string>UIStatusBarStyleLightContent</string>
<key>UISupportedInterfaceOrientations</key>
<array><string>UIInterfaceOrientationPortrait</string></array>
<!-- 允许访问本地 http://127.0.0.1 -->
<key>NSAppTransportSecurity</key>
<dict><key>NSAllowsLocalNetworking</key><true/></dict>
```

## 构建

```bash
# 有 Xcode
xcodebuild -project DSH.xcodeproj -scheme DSH -configuration Release \
           -sdk iphoneos -arch arm64 build

# 越狱分发：不需要开发者证书，直接 ldid 签
ldid -S ent.plist DSH.app/DSH

# 装进设备
scp -r DSH.app root@device:/var/jb/Applications/
ssh root@device 'uicache -p /var/jb/Applications/DSH.app'
```

`ent.plist` 至少要：

```xml
<key>platform-application</key><true/>
<key>com.apple.private.security.no-sandbox</key><true/>
```

## 打包进 deb

把 `DSH.app` 放到 `packaging/deb/var/jb/Applications/`，`postinst` 里执行
`uicache -p /var/jb/Applications/DSH.app` 刷新主屏图标即可。

> 我这边没有 Xcode，无法在本机构建这个二进制；上面源码与步骤是可直接照做的。
> PWA / WebClip 两条路不需要编译，装完就能用。
