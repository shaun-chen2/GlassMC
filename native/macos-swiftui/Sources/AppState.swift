import Foundation
import SwiftUI
import Combine

enum NavPage: String, CaseIterable {
    case home, versions, accounts, settings, theme
    var title: String {
        switch self {
        case .home: return "首页"
        case .versions: return "版本"
        case .accounts: return "账号"
        case .settings: return "设置"
        case .theme: return "外观"
        }
    }
    var icon: String {
        switch self {
        case .home: return "house"
        case .versions: return "cube.box"
        case .accounts: return "person.crop.circle"
        case .settings: return "gearshape"
        case .theme: return "paintpalette"
        }
    }
}

final class AppState: ObservableObject {
    @Published var page: NavPage = .home
    @Published var boot: Bootstrap?
    @Published var selectedVersion: String = ""
    @Published var busy = false
    @Published var status: String = "正在连接核心…"
    @Published var logText: String = ""
    @Published var offlineName: String = "Steve"
    @Published var running = false
    @Published var selectedTheme: ThemePreset = ThemePresets.all[0]
    @Published var memoryGB: Double = 4

    private var rpc: RPCClient?
    private var timer: Timer?

    init() {
        let core = AppState.findCore()
        rpc = RPCClient(corePath: core)
        start()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    deinit { timer?.invalidate() }

    static func findCore() -> String {
        if let res = Bundle.main.resourceURL?.appendingPathComponent("glassmc-core"),
           FileManager.default.isExecutableFile(atPath: res.path) {
            return res.path
        }
        // 开发期：从 build/ 目录回退到 cargo debug 产物
        let dev = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("src-tauri/target/debug/glassmc")
        if FileManager.default.isExecutableFile(atPath: dev.path) { return dev.path }
        return "/Applications/GlassMC.app/Contents/MacOS/GlassMC"
    }

    func start() {
        busy = true
        rpc?.call("bootstrap") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.busy = false
                switch result {
                case .success(let any):
                    do {
                        let b = try decodeJSON(any, Bootstrap.self)
                        self.boot = b
                        self.selectedVersion = b.config.lastVersion.isEmpty
                            ? (b.installed.first?.id ?? "")
                            : b.config.lastVersion
                        self.memoryGB = max(1, b.config.memoryGb)
                        self.running = b.running
                        self.status = b.translocated ? "从下载目录运行，首次启动会较慢" : "核心已连接"
                        if let t = b.theme {
                            self.themeFrom(t)
                        }
                        self.refreshLog()
                    } catch {
                        self.status = "启动数据解析失败：\(error.localizedDescription)"
                    }
                case .failure(let error):
                    self.status = "核心连接失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private func poll() {
        rpc?.call("game_status") { [weak self] result in
            guard case .success(let any) = result,
                  let dict = any as? [String: Any],
                  let run = dict["running"] as? Bool else { return }
            DispatchQueue.main.async { self?.running = run }
        }
        if running { refreshLog() }
    }

    func refresh() { start() }

    func select(_ version: String) {
        selectedVersion = version
        rpc?.call("save_config", ["patch": ["lastVersion": version]]) { _ in }
    }

    func launch() {
        guard !selectedVersion.isEmpty, !busy else { return }
        busy = true
        status = "正在构建启动命令…"
        rpc?.call("launch", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.busy = false
                switch result {
                case .success(let any):
                    if let d = any as? [String: Any], let pid = d["pid"] as? Int {
                        self.status = "已启动 \(self.selectedVersion)（PID \(pid)）"
                        self.running = true
                        self.refreshLog()
                    } else {
                        self.status = "已发送启动请求"
                    }
                case .failure(let error):
                    self.status = "启动失败：\(error.localizedDescription)"
                }
            }
        }
    }

    func killGame() {
        rpc?.call("kill_game") { [weak self] _ in
            DispatchQueue.main.async {
                self?.running = false
                self?.status = "已结束游戏进程"
            }
        }
    }

    func refreshLog() {
        rpc?.call("read_log", ["lines": 240]) { [weak self] result in
            guard case .success(let any) = result,
                  let d = any as? [String: Any],
                  let text = d["text"] as? String else { return }
            DispatchQueue.main.async { self?.logText = text }
        }
    }

    func addOffline() {
        let name = offlineName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { status = "名字不能为空"; return }
        busy = true
        rpc?.call("add_offline_account", ["name": name]) { [weak self] result in
            DispatchQueue.main.async {
                self?.busy = false
                if case .failure(let e) = result { self?.status = "添加失败：\(e.localizedDescription)" }
                else { self?.status = "已添加离线账号 \(name)" }
                self?.start()
            }
        }
    }

    func setActive(_ account: Account) {
        rpc?.call("set_active_account", ["id": account.id]) { [weak self] _ in
            DispatchQueue.main.async { self?.start() }
        }
    }

    func saveMemory() {
        rpc?.call("save_config", ["patch": ["memoryGb": memoryGB]]) { [weak self] _ in
            DispatchQueue.main.async { self?.status = "内存已设为 \(Int(self?.memoryGB ?? 4)) GB" }
        }
    }

    func applyPreset(_ p: ThemePreset) {
        selectedTheme = p
        let theme: [String: Any] = [
            "schema": 1, "id": p.id, "name": p.name, "mode": p.mode,
            "colors": [
                "accent": p.accent, "accent2": p.accent2, "accentHi": p.accent,
                "shell": p.shell, "sidebar": p.sidebar, "text": p.text,
                "textDim": p.text, "textDimmer": p.text, "card": "#FFFFFF",
                "input": "#FFFFFF", "sheet": p.shell, "border": p.accent
            ],
            "alpha": [
                "shell": 0.9, "sidebar": 0.7, "card": 0.07, "cardHi": 0.12,
                "input": 0.06, "sheet": 0.97, "border": 0.25, "borderHi": 0.5,
                "hover": 0.06, "active": 0.2, "glass": 1
            ],
            "radius": ["xl": 18, "lg": 14, "md": 10, "sm": 7, "shell": 14],
            "layout": ["sidebarWidth": 208, "titlebarHeight": 44, "pagePad": 18, "cardPad": 14, "navHeight": 36, "density": 1],
            "type": ["sans": "-apple-system", "mono": "Menlo"],
            "effects": ["shadow": "0 20px 44px -26px rgba(0,0,0,.95)", "shadowPop": "0 26px 70px -28px rgba(0,0,0,.85)", "borderWidth": 1],
            "overrides": [],
            "customCss": ""
        ]
        rpc?.call("theme_save", ["theme": theme]) { [weak self] result in
            DispatchQueue.main.async {
                if case .failure(let e) = result { self?.status = "主题保存失败：\(e.localizedDescription)" }
                else { self?.status = "已套用主题 \(p.name)" }
            }
        }
    }

    private func themeFrom(_ t: Theme) {
        guard let id = t.id, let p = ThemePresets.all.first(where: { $0.id == id }) else { return }
        selectedTheme = p
    }

    // MARK: - 主题色
    var accent: Color { Color(hex: selectedTheme.accent) }
    var accent2: Color { Color(hex: selectedTheme.accent2) }
    var shell: Color { Color(hex: selectedTheme.shell) }
    var sidebar: Color { Color(hex: selectedTheme.sidebar) }
    var textColor: Color { Color(hex: selectedTheme.text) }
    var isLight: Bool { selectedTheme.mode == "light" }
    var dimText: Color { textColor.opacity(0.62) }
    var card: Color { isLight ? Color.black.opacity(0.045) : Color.white.opacity(0.065) }
    var border: Color { isLight ? Color.black.opacity(0.10) : Color.white.opacity(0.12) }
}
