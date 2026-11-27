// DSH 原生壳 — 单文件 UIKit + WKWebView
//
// 不用 storyboard / 不用 Xcode 工程：
//   xcrun --sdk iphoneos swiftc -target arm64-apple-ios15.0 Sources/main.swift -o DSH.app/DSH
// 越狱分发：codesign -f -s - 或 ldid -S，装到 /var/jb/Applications/ 后 uicache。

import UIKit
import WebKit

let kPort: Int = 3081
let kLocalBase = "http://127.0.0.1:\(kPort)/"

final class ShellViewController: UIViewController {
    private let web = WKWebView()
    private let statusLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let restartButton = UIButton(type: .system)
    private var probeTimer: Timer?
    private var started = Date()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.043, green: 0.059, blue: 0.086, alpha: 1)

        // 原生界面的安全区由 UIKit 管；网页里再用 env(safe-area-inset-*) 微调
        web.translatesAutoresizingMaskIntoConstraints = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.isOpaque = false
        web.backgroundColor = .clear
        view.addSubview(web)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.text = "正在唤醒服务…"
        statusLabel.textColor = UIColor(white: 0.78, alpha: 1)
        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.textAlignment = .center
        view.addSubview(statusLabel)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = UIColor(white: 0.7, alpha: 1)
        spinner.startAnimating()
        view.addSubview(spinner)

        restartButton.translatesAutoresizingMaskIntoConstraints = false
        restartButton.setTitle("重启服务", for: .normal)
        restartButton.setTitleColor(UIColor(red: 0.36, green: 0.69, blue: 1, alpha: 1), for: .normal)
        restartButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        restartButton.addTarget(self, action: #selector(restartTapped), for: .touchUpInside)
        restartButton.isHidden = true
        view.addSubview(restartButton)

        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -14),

            restartButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            restartButton.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 12),
        ])

        waitForServer()
    }

    // MARK: - 启动探测

    private func waitForServer() {
        started = Date()
        probeTimer?.invalidate()
        probeTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            guard let self else { return }
            self.probe { alive in
                guard alive else {
                    let secs = Int(Date().timeIntervalSince(self.started))
                    self.statusLabel.text = "正在唤醒服务… \(secs)s"
                    self.restartButton.isHidden = secs < 20
                    return
                }
                timer.invalidate()
                self.showWeb()
            }
        }
        probeTimer?.fire()
    }

    private func probe(_ done: @escaping (Bool) -> Void) {
        var request = URLRequest(url: URL(string: "\(kLocalBase)?probe=\(Int(Date().timeIntervalSince1970))")!)
        request.timeoutInterval = 1.2
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let ok = (response as? HTTPURLResponse) != nil
            DispatchQueue.main.async { done(ok) }
        }.resume()
    }

    private func showWeb() {
        statusLabel.isHidden = true
        spinner.stopAnimating()
        restartButton.isHidden = false
        web.load(URLRequest(url: URL(string: kLocalBase)!))
    }

    // MARK: - 原生重启

    @objc private func restartTapped() {
        restartButton.isEnabled = false
        restartButton.setTitle("重启中…", for: .normal)
        var request = URLRequest(url: URL(string: "\(kLocalBase)dsh-purge/restart")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = #"{"reason":"native shell"}"#.data(using: .utf8)
        URLSession.shared.dataTask(with: request) { [weak self] _, _, _ in
            DispatchQueue.main.async {
                self?.statusLabel.isHidden = false
                self?.statusLabel.text = "重启中…"
                self?.spinner.startAnimating()
                self?.web.loadHTMLString("", baseURL: nil)
                self?.waitForServer()
                self?.restartButton.setTitle("重启服务", for: .normal)
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                    self?.restartButton.isEnabled = true
                }
            }
        }.resume()
    }
}

final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = ShellViewController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
