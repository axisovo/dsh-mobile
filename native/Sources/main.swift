// DSH 原生客户端 — UIKit + WKWebView
//
// 设计取舍：agent 的会话、流式渲染、Markdown、diff 全部由 dsh 的 web 前端负责，
// 原生层只做"浏览器做不到的事"：
//   1. 冷启动占位页 + 服务探测（不让用户对着白屏等 90 秒）
//   2. 原生状态条 + 原生重启按钮（不依赖页面 JS）
//   3. WebContent 进程被杀后自动重载
//   4. 键盘/安全区交给 UIKit，网页只做微调
//
// 构建：见 native/build.sh（xcrun swiftc，无需 Xcode 工程）

import UIKit
import WebKit

private let kPort: Int = 3081
private let kBase = "http://127.0.0.1:\(kPort)/"

final class RootViewController: UIViewController {
    private let web = WKWebView()
    private let warming = WarmingView()
    private var timer: Timer?
    private let launchGuard = LaunchGuard()
    private var enteredSafeMode = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.background
        launchGuard.begin()
        if launchGuard.failures >= 2 {
            enteredSafeMode = true
            DispatchQueue.main.async { [weak self] in self?.presentSafeMode() }
        }

        configureNavigationBar()
        configureWebView()

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "重启", style: .plain, target: self, action: #selector(restartTapped)
        )
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: warming.badge)

        waitForServer()
    }

    private func configureNavigationBar() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Palette.background
        appearance.titleTextAttributes = [.foregroundColor: Palette.text]
        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
    }

    private func configureWebView() {
        web.translatesAutoresizingMaskIntoConstraints = false
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never
        // 让页面自己处理安全区，避免二次内缩
        web.scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        view.addSubview(web)

        warming.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(warming)

        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            warming.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            warming.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            warming.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            warming.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24),
        ])
    }

    // MARK: - 启动探测

    private func waitForServer() {
        timer?.invalidate()
        warming.setState(.waiting, detail: "正在唤醒服务…")
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] t in
            guard let self else { return }
            self.probe { alive in
                guard alive else {
                    let secs = Int(self.warming.elapsed)
                    self.warming.setState(.waiting, detail: secs >= 20 ? "已等待 \(secs)s · 可点右上角重启" : "正在唤醒服务… \(secs)s")
                    return
                }
                t.invalidate()
                self.showWeb()
            }
        }
        timer?.fire()
    }

    private func probe(_ done: @escaping (Bool) -> Void) {
        var request = URLRequest(url: URL(string: "\(kBase)?probe=\(Int(Date().timeIntervalSince1970))")!)
        request.timeoutInterval = 1.2
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let ok = (response as? HTTPURLResponse) != nil
            DispatchQueue.main.async { done(ok) }
        }.resume()
    }

    private func presentSafeMode() {
        let safe = SafeModeViewController(guardRef: launchGuard)
        let nav = UINavigationController(rootViewController: safe)
        nav.modalPresentationStyle = .formSheet
        present(nav, animated: true)
    }

    private func showWeb() {
        launchGuard.succeeded()
        warming.isHidden = true
        warming.badge.setState(.online)
        if web.url == nil {
            web.load(URLRequest(url: URL(string: kBase)!))
        }
    }

    // MARK: - 重启

    @objc private func restartTapped() {
        warming.isHidden = false
        warming.badge.setState(.busy)
        warming.setState(.busy, detail: "重启中…")
        var request = URLRequest(url: URL(string: "\(kBase)dsh-purge/restart")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = #"{"reason":"native app"}"#.data(using: .utf8)
        URLSession.shared.dataTask(with: request) { [weak self] _, _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if error != nil {
                    self.warming.setState(.failed, detail: "重启请求失败，检查服务是否在跑")
                    self.warming.badge.setState(.offline)
                    return
                }
                self.web.stopLoading()
                self.waitForServer()
            }
        }.resume()
    }
}

extension RootViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        warming.isHidden = true
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        warming.isHidden = false
        warming.setState(.waiting, detail: "页面加载失败，重试中…")
        if launchGuard.failed() && !enteredSafeMode {
            enteredSafeMode = true
            presentSafeMode()
            return
        }
        waitForServer()
    }

    // WebContent 进程被系统回收时，网页会变白屏；这里自动重载
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        warming.isHidden = false
        warming.setState(.busy, detail: "页面进程被回收，正在恢复…")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.web.reload()
        }
    }
}

// MARK: - 检查清单（与 CLI 的 shared/doctor.checks.json 同一份）

struct DoctorCheck: Decodable {
    let id: String
    let label: String
    let type: String
    let url: String?
    let path: String?
    let soft: Bool?
    let hint: String?
}

struct DoctorChecklist: Decodable {
    let checks: [DoctorCheck]
}

enum DoctorLoader {
    /// 从 App bundle 里读清单；缺了就返回空数组（壳自己不会崩）
    static func load() -> [DoctorCheck] {
        guard let url = Bundle.main.url(forResource: "doctor.checks", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode(DoctorChecklist.self, from: data) else {
            return []
        }
        return list.checks
    }
}

// MARK: - 启动失败跟踪 / 安全模式

/// 记录连续启动失败次数；两次失败后进安全模式，避免"越调越坏"。
final class LaunchGuard {
    private let key = "dsh.launch.failures"
    private let stamp = "dsh.launch.lastFailure"
    private var startedAt = Date()

    var failures: Int { UserDefaults.standard.integer(forKey: key) }

    func begin() { startedAt = Date() }

    /// 成功进入网页时调用
    func succeeded() { UserDefaults.standard.set(0, forKey: key) }

    /// 加载失败/超时时调用；返回是否应进入安全模式
    func failed() -> Bool {
        let recent = Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: stamp) < 600
        let next = (recent ? failures : 0) + 1
        UserDefaults.standard.set(next, forKey: key)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: stamp)
        return next >= 2
    }

    func reset() {
        UserDefaults.standard.set(0, forKey: key)
        UserDefaults.standard.set(0, forKey: stamp)
    }

    var elapsed: TimeInterval { Date().timeIntervalSince(startedAt) }
}

/// 安全模式面板：不加载网页，只显示诊断结果与修复动作。
final class SafeModeViewController: UIViewController {
    private let guardRef: LaunchGuard
    private let stack = UIStackView()
    private let statusLabel = UILabel()
    private let detailLabel = UILabel()

    init(guardRef: LaunchGuard) {
        self.guardRef = guardRef
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) 未实现") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.background
        launchGuard.begin()
        if launchGuard.failures >= 2 {
            enteredSafeMode = true
            DispatchQueue.main.async { [weak self] in self?.presentSafeMode() }
        }
        title = "DSH 安全模式"

        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        statusLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        statusLabel.textColor = Palette.text
        statusLabel.numberOfLines = 0
        detailLabel.font = .systemFont(ofSize: 12, weight: .regular)
        detailLabel.textColor = Palette.dim
        detailLabel.numberOfLines = 0

        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(detailLabel)
        stack.addArrangedSubview(makeButton("重新诊断", #selector(runDoctor)))
        stack.addArrangedSubview(makeButton("重启服务", #selector(restartServer)))
        stack.addArrangedSubview(makeButton("清空缓存后重试", #selector(clearAndRetry)))
        stack.addArrangedSubview(makeButton("退出安全模式", #selector(exitSafeMode)))

        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
        ])

        runDoctor()
    }

    private func makeButton(_ title: String, _ action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        button.backgroundColor = Palette.accent.withAlphaComponent(0.15)
        button.layer.cornerRadius = 12
        button.heightAnchor.constraint(equalToConstant: 46).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    // MARK: 诊断

    @objc private func runDoctor() {
        statusLabel.text = "诊断中…"
        detailLabel.text = ""

        let checks = DoctorLoader.load()
        guard !checks.isEmpty else {
            statusLabel.text = "缺少检查清单"
            detailLabel.text = "doctor.checks.json 未打进 App bundle"
            return
        }

        var lines: [String] = ["连续失败：\(guardRef.failures) 次"]
        var problems = 0
        let group = DispatchGroup()

        for check in checks {
            guard check.type == "http", let raw = check.url, let url = URL(string: raw) else { continue }
            group.enter()
            probe(url.absoluteString) { ok in
                if ok {
                    lines.append("✓ \(check.label)")
                } else if check.soft == true {
                    lines.append("! \(check.label)（可选）\(check.hint.map { " · " + $0 } ?? "")")
                } else {
                    problems += 1
                    lines.append("✗ \(check.label)\(check.hint.map { " · " + $0 } ?? "")")
                }
                group.leave()
            }
        }

        group.notify(queue: .main) { [weak self] in
            lines.append("✓ 系统 iOS \(UIDevice.current.systemVersion)")
            self?.statusLabel.text = problems == 0 ? "服务正常，可以退出安全模式" : "发现问题 \(problems) 项"
            self?.detailLabel.text = lines.joined(separator: "\n")
        }
    }

    private func probe(_ url: String, done: @escaping (Bool) -> Void) {
        var request = URLRequest(url: URL(string: url)!)
        request.timeoutInterval = 1.5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            done(code > 0 && code < 500)
        }.resume()
    }

    // MARK: 动作

    @objc private func restartServer() {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:3081/dsh-purge/restart")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = #"{"reason":"safe mode"}"#.data(using: .utf8)
        URLSession.shared.dataTask(with: request) { _, _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.runDoctor() }
        }.resume()
    }

    @objc private func clearAndRetry() {
        WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: .distantPast
        ) { [weak self] in
            DispatchQueue.main.async {
                self?.guardRef.reset()
                self?.dismiss(animated: true)
            }
        }
    }

    @objc private func exitSafeMode() {
        guardRef.reset()
        dismiss(animated: true)
    }
}

// MARK: - 占位视图

private enum Palette {
    static let background = UIColor(red: 0.043, green: 0.059, blue: 0.086, alpha: 1)
    static let text = UIColor(red: 0.80, green: 0.83, blue: 0.90, alpha: 1)
    static let dim = UIColor(red: 0.49, green: 0.53, blue: 0.61, alpha: 1)
    static let accent = UIColor(red: 0.36, green: 0.69, blue: 1.0, alpha: 1)
    static let ok = UIColor(red: 0.55, green: 0.91, blue: 0.60, alpha: 1)
    static let warn = UIColor(red: 1.0, green: 0.82, blue: 0.40, alpha: 1)
    static let err = UIColor(red: 1.0, green: 0.61, blue: 0.61, alpha: 1)
}

final class StatusBadge: UIView {
    enum State { case waiting, online, busy, offline }
    private let dot = UIView()
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.layer.cornerRadius = 4
        addSubview(dot)

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = Palette.dim
        addSubview(label)

        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 8),
            dot.heightAnchor.constraint(equalToConstant: 8),
            dot.leadingAnchor.constraint(equalTo: leadingAnchor),
            dot.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.topAnchor.constraint(equalTo: topAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        setState(.waiting)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) 未实现") }

    // UIBarButtonItem 的 customView 不会自动从子视图推导尺寸，必须自己给
    override var intrinsicContentSize: CGSize {
        CGSize(width: 8 + 6 + label.intrinsicContentSize.width, height: 20)
    }

    func setState(_ state: State) {
        switch state {
        case .waiting: dot.backgroundColor = Palette.warn; label.text = "启动中"
        case .online: dot.backgroundColor = Palette.ok; label.text = "在线"
        case .busy: dot.backgroundColor = Palette.accent; label.text = "重启中"
        case .offline: dot.backgroundColor = Palette.err; label.text = "离线"
        }
    }
}

final class WarmingView: UIView {
    enum State { case waiting, busy, failed }

    let badge = StatusBadge()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let title = UILabel()
    private let detail = UILabel()
    private let started = Date()

    var elapsed: TimeInterval { Date().timeIntervalSince(started) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = Palette.dim
        spinner.startAnimating()
        addSubview(spinner)

        title.translatesAutoresizingMaskIntoConstraints = false
        title.text = "DSH"
        title.font = .systemFont(ofSize: 24, weight: .semibold)
        title.textColor = Palette.text
        title.textAlignment = .center
        addSubview(title)

        detail.translatesAutoresizingMaskIntoConstraints = false
        detail.text = "正在唤醒服务…"
        detail.font = .systemFont(ofSize: 13, weight: .regular)
        detail.textColor = Palette.dim
        detail.textAlignment = .center
        detail.numberOfLines = 0
        addSubview(detail)

        NSLayoutConstraint.activate([
            spinner.topAnchor.constraint(equalTo: topAnchor),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),

            title.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 16),
            title.leadingAnchor.constraint(equalTo: leadingAnchor),
            title.trailingAnchor.constraint(equalTo: trailingAnchor),

            detail.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            detail.leadingAnchor.constraint(equalTo: leadingAnchor),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor),
            detail.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) 未实现") }

    func setState(_ state: State, detail text: String) {
        detail.text = text
        switch state {
        case .waiting:
            spinner.startAnimating()
            title.textColor = Palette.text
        case .busy:
            spinner.startAnimating()
            title.textColor = Palette.accent
        case .failed:
            spinner.stopAnimating()
            title.textColor = Palette.err
        }
    }
}

// MARK: - 入口

final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let nav = UINavigationController(rootViewController: RootViewController())
        nav.navigationBar.prefersLargeTitles = false
        window.rootViewController = nav
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
