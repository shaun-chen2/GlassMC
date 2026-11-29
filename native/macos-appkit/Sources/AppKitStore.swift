import Foundation
import AppKit

final class AppKitStore {
    var boot: Bootstrap?
    var page = 0
    var selectedVersion = ""
    var offlineName = "Steve"
    var memoryGB: Double = 4
    var running = false
    var busy = false
    var logText = ""
    var status = "正在连接核心…"
    var theme: ThemePreset = ThemePresets.all[0]

    var onChange: (() -> Void)?
    private let rpc: RPCClient

    init() {
        rpc = RPCClient(corePath: AppKitStore.findCore())
    }

    static func findCore() -> String {
        if let res = Bundle.main.resourceURL?.appendingPathComponent("glassmc-core"),
           FileManager.default.isExecutableFile(atPath: res.path) {
            return res.path
        }
        let dev = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("src-tauri/target/debug/glassmc")
        if FileManager.default.isExecutableFile(atPath: dev.path) { return dev.path }
        return "/Applications/GlassMC.app/Contents/MacOS/GlassMC"
    }

    private func changed() {
        DispatchQueue.main.async { [weak self] in self?.onChange?() }
    }

    func start() {
        busy = true
        rpc.call("bootstrap") { [weak self] result in
            guard let self = self else { return }
            self.busy = false
            switch result {
            case .success(let any):
                do {
                    let b = try decodeJSON(any, Bootstrap.self)
                    self.boot = b
                    self.selectedVersion = b.config.lastVersion.isEmpty ? (b.installed.first?.id ?? "") : b.config.lastVersion
                    self.memoryGB = max(1, b.config.memoryGb)
                    self.running = b.running
                    self.status = b.translocated ? "从下载目录运行，首次启动会较慢" : "核心已连接"
                    if let id = b.theme?.id, let p = ThemePresets.all.first(where: { $0.id == id }) { self.theme = p }
                    self.refreshLog()
                } catch {
                    self.status = "启动数据解析失败：\(error.localizedDescription)"
                    self.changed()
                }
            case .failure(let error):
                self.status = "核心连接失败：\(error.localizedDescription)"
                self.changed()
            }
        }
    }

    func selectVersion(_ id: String) {
        selectedVersion = id
        rpc.call("save_config", ["patch": ["lastVersion": id]]) { _ in }
        changed()
    }

    func launch() {
        guard !selectedVersion.isEmpty, !busy else { return }
        busy = true
        status = "正在构建启动命令…"
        changed()
        rpc.call("launch", ["versionId": selectedVersion]) { [weak self] result in
            guard let self = self else { return }
            self.busy = false
            switch result {
            case .success(let any):
                if let d = any as? [String: Any], let pid = d["pid"] as? Int {
                    self.status = "已启动 \(self.selectedVersion)（PID \(pid)）"
                    self.running = true
                } else {
                    self.status = "已发送启动请求"
                }
            case .failure(let error):
                self.status = "启动失败：\(error.localizedDescription)"
            }
            self.refreshLog()
            self.changed()
        }
    }

    func killGame() {
        rpc.call("kill_game") { [weak self] _ in
            self?.running = false
            self?.status = "已结束游戏进程"
            self?.changed()
        }
    }

    func refreshLog() {
        rpc.call("read_log", ["lines": 240]) { [weak self] result in
            guard let self = self, case .success(let any) = result,
                  let d = any as? [String: Any], let text = d["text"] as? String else { return }
            self.logText = text
            self.changed()
        }
    }

    func addOffline() {
        let name = offlineName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { status = "名字不能为空"; changed(); return }
        busy = true
        rpc.call("add_offline_account", ["name": name]) { [weak self] result in
            guard let self = self else { return }
            self.busy = false
            if case .failure(let e) = result { self.status = "添加失败：\(e.localizedDescription)" }
            else { self.status = "已添加离线账号 \(name)" }
            self.start()
        }
    }

    func setActive(_ account: Account) {
        rpc.call("set_active_account", ["id": account.id]) { [weak self] _ in self?.start() }
    }

    func saveMemory() {
        rpc.call("save_config", ["patch": ["memoryGb": memoryGB]]) { [weak self] _ in
            guard let self = self else { return }
            self.status = "内存已设为 \(Int(self.memoryGB)) GB"
            self.changed()
        }
    }

    func applyTheme(_ p: ThemePreset) {
        theme = p
        let dict: [String: Any] = [
            "schema": 1, "id": p.id, "name": p.name, "mode": p.mode,
            "colors": ["accent": p.accent, "accent2": p.accent2, "accentHi": p.accent,
                        "shell": p.shell, "sidebar": p.sidebar, "text": p.text,
                        "textDim": p.text, "textDimmer": p.text, "card": "#FFFFFF",
                        "input": "#FFFFFF", "sheet": p.shell, "border": p.accent],
            "alpha": ["shell": 0.9, "sidebar": 0.7, "card": 0.07, "cardHi": 0.12, "input": 0.06,
                       "sheet": 0.97, "border": 0.25, "borderHi": 0.5, "hover": 0.06, "active": 0.2, "glass": 1],
            "radius": ["xl": 18, "lg": 14, "md": 10, "sm": 7, "shell": 14],
            "layout": ["sidebarWidth": 208, "titlebarHeight": 44, "pagePad": 18, "cardPad": 14, "navHeight": 36, "density": 1],
            "type": ["sans": "-apple-system", "mono": "Menlo"],
            "effects": ["shadow": "0 20px 44px -26px rgba(0,0,0,.95)", "shadowPop": "0 26px 70px -28px rgba(0,0,0,.85)", "borderWidth": 1],
            "overrides": [], "customCss": ""
        ]
        rpc.call("theme_save", ["theme": dict]) { [weak self] _ in
            self?.status = "已套用主题 \(p.name)"
            self?.changed()
        }
        changed()
    }

    // 颜色
    var accent: NSColor { NSColor(hex: theme.accent) }
    var accent2: NSColor { NSColor(hex: theme.accent2) }
    var shellColor: NSColor { NSColor(hex: theme.shell) }
    var sidebarColor: NSColor { NSColor(hex: theme.sidebar) }
    var textColor: NSColor { NSColor(hex: theme.text) }
    var dimColor: NSColor { NSColor(hex: theme.text).withAlphaComponent(0.62) }
    var cardColor: NSColor { theme.mode == "light" ? NSColor.black.withAlphaComponent(0.045) : NSColor.white.withAlphaComponent(0.065) }
    var borderColor: NSColor { theme.mode == "light" ? NSColor.black.withAlphaComponent(0.12) : NSColor.white.withAlphaComponent(0.12) }
    var isLight: Bool { theme.mode == "light" }
}

extension NSColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let v = UInt64(s, radix: 16) else { self.init(white: 0.5, alpha: 1); return }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
                  green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255,
                  alpha: 1)
    }
}
