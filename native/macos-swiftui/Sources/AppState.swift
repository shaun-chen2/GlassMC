import Foundation
import SwiftUI
import Combine

enum NavPage: String, CaseIterable {
    case home, versions, install, mods, saves, packs, online, servers, diagnostics, frp, tune, community, update, tasks, about, accounts, settings, theme
    var title: String {
        switch self {
        case .home: return "首页"
        case .versions: return "版本"
        case .install: return "安装"
        case .mods: return "模组"
        case .saves: return "存档"
        case .packs: return "整合包"
        case .online: return "联机"
        case .servers: return "服务器"
        case .diagnostics: return "诊断"
        case .frp: return "穿透"
        case .tune: return "调优"
        case .community: return "社区"
        case .update: return "更新"
        case .tasks: return "任务"
        case .about: return "关于"
        case .accounts: return "账号"
        case .settings: return "设置"
        case .theme: return "外观"
        }
    }
    var icon: String {
        switch self {
        case .home: return "house"
        case .versions: return "cube.box"
        case .install: return "arrow.down.circle"
        case .mods: return "puzzlepiece.extension"
        case .saves: return "archivebox"
        case .packs: return "shippingbox"
        case .online: return "network"
        case .servers: return "server.rack"
        case .diagnostics: return "stethoscope"
        case .frp: return "arrow.triangle.branch"
        case .tune: return "slider.horizontal.3"
        case .community: return "text.bubble"
        case .update: return "arrow.triangle.2.circlepath"
        case .tasks: return "list.bullet.rectangle"
        case .about: return "info.circle"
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
    @Published var activeTheme: Theme = AppState.fallbackTheme()
    @Published var memoryGB: Double = 4
    @Published var remoteVersions: [RemoteVersion] = []
    @Published var remoteLoading = false
    @Published var installTask: String?
    @Published var installProgress: Double = 0
    @Published var installLabel = ""
    @Published var javaCandidates: [JavaCandidate] = []
    @Published var remoteQuery = ""
    @Published var remoteLimit = 80
    @Published var loaderKind = "fabric"
    @Published var loaderGame = ""
    @Published var loaderVersions: [String] = []
    @Published var loaderVersion = ""
    @Published var loaderLoading = false
    @Published var mods: [InstalledMod] = []
    @Published var mrQuery = ""
    @Published var mrHits: [SearchHit] = []
    @Published var mrTotal = 0
    @Published var mrLoading = false
    @Published var mrGame = ""
    @Published var mrLoader = "fabric"
    @Published var saves: [WorldInfo] = []
    @Published var backups: [BackupInfo] = []
    @Published var packPath = ""
    @Published var packInfo: PackIndex?
    @Published var packs: [PackRecord] = []
    @Published var crash: CrashExplain?
    @Published var cleanup: [CleanupItem] = []
    @Published var tc: TcSnapshot?
    @Published var tcBusy = false
    @Published var tcRoom = ""
    @Published var servers: [ServerEntry] = []
    @Published var serverName = ""
    @Published var serverAddress = ""
    @Published var serverPort = "25565"
    @Published var frpStatus: FrpStatus?
    @Published var frpConfig = FrpConfig()
    @Published var tweaks: TweakPrefs?
    @Published var memRec: MemRecommend?
    @Published var updateInfo: UpdateInfo?
    @Published var shareText = ""
    @Published var mcbbsText = ""
    @Published var tasks: [TaskInfo] = []
    @Published var marketThemes: [ThemeMarketItem] = []

    private var rpc: RPCClient?
    private var timer: Timer?

    init() {
        let core = AppState.findCore()
        rpc = RPCClient(corePath: core)
        rpc?.onNotification = { [weak self] note in
            guard let self = self else { return }
            let method = note["method"] as? String ?? ""
            let p = note["params"] as? [String: Any] ?? [:]
            DispatchQueue.main.async { self.handleTask(method, p) }
        }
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
                        if self.mrGame.isEmpty { self.mrGame = self.selectedVersion }
                        if self.loaderGame.isEmpty { self.loaderGame = self.selectedVersion }
                        if self.loaderGame.isEmpty { self.loaderGame = b.installed.first?.id ?? "" }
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

    func loadRemote() {
        guard !remoteLoading, remoteVersions.isEmpty else { return }
        remoteLoading = true
        rpc?.call("versions_remote", ["includeSnapshots": false], timeout: 90) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.remoteLoading = false
                switch result {
                case .success(let any):
                    if let list = try? decodeJSON(any, [RemoteVersion].self) {
                        self.remoteVersions = list.sorted { $0.id.localizedStandardCompare($1.id) == .orderedDescending }
                    }
                case .failure(let e):
                    self.status = "远程版本读取失败：\(e.localizedDescription)"
                }
            }
        }
    }

    var filteredRemote: [RemoteVersion] {
        let q = remoteQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = q.isEmpty ? remoteVersions : remoteVersions.filter { $0.id.lowercased().contains(q) }
        return Array(list.prefix(remoteLimit))
    }

    func loadMoreRemote() { remoteLimit += 80 }

    func loadLoaderVersions() {
        guard !loaderGame.isEmpty, !loaderLoading else { return }
        loaderLoading = true
        rpc?.call("loader_versions", ["kind": loaderKind, "game": loaderGame], timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.loaderLoading = false
                switch result {
                case .success(let any):
                    self.loaderVersions = (try? decodeJSON(any, [String].self)) ?? []
                    self.loaderVersion = self.loaderVersions.first ?? ""
                case .failure(let e):
                    self.status = "加载器版本读取失败：\(e.localizedDescription)"
                }
            }
        }
    }

    func installLoader() {
        guard installTask == nil, !loaderGame.isEmpty, !loaderVersion.isEmpty else { return }
        installProgress = 0
        installLabel = "准备安装 \(loaderKind) \(loaderVersion)"
        rpc?.call("loader_install_start", [
            "kind": loaderKind, "game": loaderGame, "loaderVersion": loaderVersion
        ], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                }
            }
        }
    }

    func removeJava(_ feature: Int) {
        rpc?.call("java_remove", ["feature": feature]) { [weak self] _ in
            DispatchQueue.main.async { self?.start() }
        }
    }

    func deleteVersion(_ id: String) {
        rpc?.call("version_delete", ["versionId": id]) { [weak self] _ in
            DispatchQueue.main.async { self?.start() }
        }
    }

    func loadMods() {
        rpc?.call("mods_scan", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [InstalledMod].self) {
                    self.mods = list
                }
            }
        }
    }

    func searchMods() {
        guard !mrLoading else { return }
        mrLoading = true
        rpc?.call("modrinth_search", [
            "query": mrQuery, "game": mrGame, "loader": mrLoader, "offset": 0
        ], timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.mrLoading = false
                switch result {
                case .success(let any):
                    if let r = try? decodeJSON(any, SearchResponse.self) {
                        self.mrHits = r.hits
                        self.mrTotal = r.total
                    }
                case .failure(let e):
                    self.status = "模组搜索失败：\(e.localizedDescription)"
                }
            }
        }
    }

    func installMod(_ hit: SearchHit) {
        guard installTask == nil else { return }
        installProgress = 0
        installLabel = "准备安装 \(hit.title)"
        rpc?.call("modrinth_install_start", [
            "versionId": selectedVersion,
            "projectId": hit.projectId,
            "game": mrGame,
            "loader": mrLoader,
            "includeOptional": false
        ], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                }
            }
        }
    }

    func loadDiagnostics() {
        rpc?.call("diagnostics_crash", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result { self.crash = try? decodeJSON(any, CrashExplain.self) }
            }
        }
        rpc?.call("diagnostics_cleanup_scan", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [CleanupItem].self) {
                    self.cleanup = list
                }
            }
        }
    }

    func exportLogs() {
        rpc?.call("diagnostics_logs_export", ["versionId": selectedVersion], timeout: 120) { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result, let d = any as? [String: Any], let p = d["path"] as? String {
                    self?.status = "日志已导出：\(p)"
                }
            }
        }
    }

    func loadMarket() {
        rpc?.call("theme_market_list", timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let idx = try? decodeJSON(any, ThemeMarketIndex.self) {
                    self.marketThemes = idx.themes
                }
            }
        }
    }

    func applyMarketTheme(_ id: String) {
        rpc?.call("theme_market_get", ["id": id], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let t = try? decodeJSON(any, Theme.self) {
                    self.saveTheme(t)
                }
            }
        }
    }

    func loadTasks() {
        rpc?.call("tasks_list") { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result, let list = try? decodeJSON(any, [TaskInfo].self) {
                    self?.tasks = list
                }
            }
        }
    }

    func cancelTask(_ id: String) {
        rpc?.call("tasks_cancel", ["taskId": id]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadTasks() }
        }
    }

    func loadFrp() {
        rpc?.call("frp_status") { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result { self?.frpStatus = try? decodeJSON(any, FrpStatus.self) }
            }
        }
        rpc?.call("frp_config_get") { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result, let c = try? decodeJSON(any, FrpConfig.self) {
                    self?.frpConfig = c
                }
            }
        }
    }

    func saveFrp() {
        let c = frpConfig
        rpc?.call("frp_config_save", ["config": [
            "serverAddr": c.serverAddr, "serverPort": c.serverPort, "token": c.token,
            "remotePort": c.remotePort, "localPort": c.localPort, "protocol": c.`protocol`
        ]]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadFrp() }
        }
    }

    func frpStart() { rpc?.call("frp_start") { [weak self] _ in DispatchQueue.main.async { self?.loadFrp() } } }
    func frpStop() { rpc?.call("frp_stop") { [weak self] _ in DispatchQueue.main.async { self?.loadFrp() } } }

    func loadTweaks() {
        rpc?.call("tweaks_get") { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result { self?.tweaks = try? decodeJSON(any, TweakPrefs.self) }
            }
        }
        rpc?.call("memory_recommend", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result { self?.memRec = try? decodeJSON(any, MemRecommend.self) }
            }
        }
    }

    func setTweak(_ key: String, _ value: Any) {
        rpc?.call("tweaks_set", ["patch": [key: value]]) { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result { self?.tweaks = try? decodeJSON(any, TweakPrefs.self) }
            }
        }
    }

    func loadCommunity() {
        rpc?.call("community_share_text", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result, let d = any as? [String: Any] { self?.shareText = d["text"] as? String ?? "" }
            }
        }
        rpc?.call("community_mcbbs_template") { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result, let d = any as? [String: Any] { self?.mcbbsText = d["text"] as? String ?? "" }
            }
        }
    }

    func copyText(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        status = "已复制到剪贴板"
    }

    func checkUpdate() {
        rpc?.call("update_check", timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result { self?.updateInfo = try? decodeJSON(any, UpdateInfo.self) }
            }
        }
    }

    func loadServers() {
        rpc?.call("servers_list") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [ServerEntry].self) {
                    self.servers = list
                }
            }
        }
    }

    func addServer() {
        guard !serverAddress.isEmpty else { return }
        rpc?.call("servers_add", ["name": serverName, "address": serverAddress, "port": Int(serverPort) ?? 25565]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [ServerEntry].self) {
                    self.servers = list
                    self.serverName = ""
                    self.serverAddress = ""
                }
            }
        }
    }

    func removeServer(_ id: String) {
        rpc?.call("servers_remove", ["id": id]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [ServerEntry].self) {
                    self.servers = list
                }
            }
        }
    }

    func pingServers() {
        rpc?.call("servers_ping_all", timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [ServerEntry].self) {
                    self.servers = list
                }
            }
        }
    }

    func loadOnline() {
        rpc?.call("tc_snapshot") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result { self.tc = try? decodeJSON(any, TcSnapshot.self) }
            }
        }
    }

    func tcRefresh() {
        tcBusy = true
        rpc?.call("tc_refresh", timeout: 300) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func tcCreateRoom() {
        let player = boot?.activeAccount?.username ?? "Player"
        tcBusy = true
        rpc?.call("tc_create_room", ["player": player], timeout: 60) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func tcJoinRoom(_ room: String) {
        let player = boot?.activeAccount?.username ?? "Player"
        tcBusy = true
        rpc?.call("tc_join_room", ["room": room, "player": player], timeout: 60) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func tcLeave() {
        tcBusy = true
        rpc?.call("tc_leave", timeout: 30) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func inspectPack() {
        guard !packPath.isEmpty else { return }
        rpc?.call("modpack_inspect", ["path": packPath], timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let any):
                    self.packInfo = try? decodeJSON(any, PackIndex.self)
                case .failure(let e):
                    self.status = "整合包检查失败：\(e.localizedDescription)"
                }
            }
        }
    }

    func importPack() {
        guard installTask == nil, !packPath.isEmpty else { return }
        installProgress = 0
        installLabel = "准备导入整合包"
        rpc?.call("modpack_import_start", ["path": packPath], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                }
            }
        }
    }

    func loadPacks() {
        rpc?.call("modpack_list") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [PackRecord].self) {
                    self.packs = list
                }
            }
        }
    }

    func exportPack() {
        guard !selectedVersion.isEmpty else { return }
        let dest = NSString(string: "~/Downloads/\(selectedVersion).mrpack").expandingTildeInPath
        rpc?.call("modpack_export", [
            "versionId": selectedVersion, "destination": dest,
            "name": selectedVersion, "summary": "GlassMC 导出"
        ], timeout: 300) { [weak self] _ in
            DispatchQueue.main.async { self?.loadPacks() }
        }
    }

    func loadSaves() {
        rpc?.call("saves_list", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [WorldInfo].self) {
                    self.saves = list
                }
            }
        }
        rpc?.call("saves_list_backups", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [BackupInfo].self) {
                    self.backups = list
                }
            }
        }
    }

    func backupWorld(_ world: WorldInfo) {
        busy = true
        rpc?.call("saves_backup", ["versionId": selectedVersion, "saveId": world.id, "label": world.name], timeout: 300) { [weak self] _ in
            DispatchQueue.main.async {
                self?.busy = false
                self?.loadSaves()
            }
        }
    }

    func restoreBackup(_ b: BackupInfo) {
        busy = true
        rpc?.call("saves_restore", ["versionId": selectedVersion, "backupId": b.id], timeout: 300) { [weak self] _ in
            DispatchQueue.main.async {
                self?.busy = false
                self?.loadSaves()
            }
        }
    }

    func deleteBackup(_ b: BackupInfo) {
        rpc?.call("saves_delete_backup", ["backupId": b.id]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadSaves() }
        }
    }

    func toggleMod(_ mod: InstalledMod, enabled: Bool) {
        rpc?.call("mods_toggle", ["path": mod.path, "enabled": enabled]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadMods() }
        }
    }

    func deleteMod(_ mod: InstalledMod) {
        rpc?.call("mods_delete", ["path": mod.path]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadMods() }
        }
    }

    func loadJavaCandidates() {
        guard javaCandidates.isEmpty else { return }
        rpc?.call("java_candidates") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [JavaCandidate].self) {
                    self.javaCandidates = list
                }
            }
        }
    }

    func installJava(_ feature: Int) {
        guard installTask == nil else { return }
        installProgress = 0
        installLabel = "准备安装 Java \(feature)"
        rpc?.call("java_install_start", ["feature": feature], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                    self.status = "正在安装 Java \(feature)"
                }
            }
        }
    }

    func install(_ id: String) {
        guard !id.isEmpty, installTask == nil else { return }
        installProgress = 0
        installLabel = "准备安装 \(id)"
        rpc?.call("install_start", ["versionId": id], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let any):
                    if let d = any as? [String: Any], let tid = d["taskId"] as? String {
                        self.installTask = tid
                        self.status = "正在安装 \(id)"
                    }
                case .failure(let e):
                    self.installLabel = "安装失败：\(e.localizedDescription)"
                }
            }
        }
    }

    func cancelInstall() {
        guard let tid = installTask else { return }
        rpc?.call("tasks_cancel", ["taskId": tid]) { _ in }
    }

    private func handleTask(_ method: String, _ p: [String: Any]) {
        guard let tid = p["taskId"] as? String, tid == installTask else { return }
        switch method {
        case "task.progress":
            installProgress = p["frac"] as? Double ?? installProgress
            installLabel = p["label"] as? String ?? installLabel
        case "task.done":
            installProgress = 1
            installLabel = "安装完成"
            installTask = nil
            loadMods()
            start()
        case "task.error":
            installLabel = "安装失败：\(p["message"] as? String ?? "未知错误")"
            installTask = nil
        default:
            break
        }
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
        let t = AppState.theme(from: p)
        activeTheme = t
        saveTheme(t)
    }

    /// 工作室实时预览：只改内存里的当前主题，保存按钮才写盘。
    func previewTheme(_ t: Theme) {
        activeTheme = t
        if let id = t.id, let p = ThemePresets.all.first(where: { $0.id == id }) { selectedTheme = p }
    }

    func saveTheme(_ t: Theme) {
        previewTheme(t)
        guard let data = try? JSONEncoder().encode(t),
              let obj = try? JSONSerialization.jsonObject(with: data) else { return }
        rpc?.call("theme_save", ["theme": obj]) { [weak self] result in
            DispatchQueue.main.async {
                if case .failure(let e) = result { self?.status = "主题保存失败：\(e.localizedDescription)" }
                else { self?.status = "已保存主题 \(t.name ?? "")" }
            }
        }
    }

    private func themeFrom(_ t: Theme) {
        activeTheme = t
        if let id = t.id, let p = ThemePresets.all.first(where: { $0.id == id }) { selectedTheme = p }
    }

    static func fallbackTheme() -> Theme {
        let json = """
        {"schema":1,"id":"liquid-glass","name":"液态玻璃","mode":"dark",
         "colors":{"accent":"#5F9FD6","accent2":"#8B7FE8","accentHi":"#93C7F0","ok":"#4ADE80","warn":"#E5C07B","danger":"#F87171","shell":"#080E18","sidebar":"#040910","card":"#FFFFFF","input":"#FFFFFF","sheet":"#0F1621","text":"#EDF4FD","textDim":"#A9BCD2","textDimmer":"#7E92A9","border":"#88B4DC"},
         "alpha":{"shell":0.84,"sidebar":0.52,"card":0.062,"cardHi":0.095,"input":0.055,"sheet":0.97,"border":0.17,"borderHi":0.34,"hover":0.055,"active":0.17,"glass":1},
         "radius":{"xl":18,"lg":14,"md":10,"sm":7,"shell":14},
         "layout":{"sidebarWidth":208,"titlebarHeight":44,"pagePad":18,"cardPad":14,"navHeight":36,"density":1},
         "type":{"sans":"-apple-system","mono":"Menlo"},
         "effects":{"shadow":"0 20px 44px -26px rgba(18,18,18,.95)","shadowPop":"0 26px 70px -28px rgba(18,18,18,.85)","borderWidth":1}}
        """
        return (try? JSONDecoder().decode(Theme.self, from: Data(json.utf8))) ?? Theme()
    }

    static func theme(from p: ThemePreset) -> Theme {
        var t = fallbackTheme()
        t.id = p.id; t.name = p.name; t.mode = p.mode
        t.colors?.accent = p.accent
        t.colors?.accent2 = p.accent2
        t.colors?.accentHi = p.accent
        t.colors?.shell = p.shell
        t.colors?.sidebar = p.sidebar
        t.colors?.text = p.text
        t.colors?.textDim = p.text
        t.colors?.textDimmer = p.text
        t.colors?.border = p.accent
        t.colors?.sheet = p.shell
        if p.mode == "light" {
            t.alpha?.shell = 0.88; t.alpha?.sidebar = 0.55; t.alpha?.card = 0.70
            t.alpha?.cardHi = 0.92; t.alpha?.input = 0.78; t.alpha?.border = 0.14; t.alpha?.borderHi = 0.28
        }
        if p.id == "contrast" {
            t.radius?.xl = 4; t.radius?.lg = 3; t.radius?.md = 2; t.radius?.sm = 2; t.radius?.shell = 0
            t.effects?.borderWidth = 2; t.effects?.shadow = "none"; t.effects?.shadowPop = "none"
        }
        return t
    }

    // MARK: - 主题色
    var accent: Color { Color(hex: activeTheme.colors?.accent ?? "#5F9FD6") }
    var accent2: Color { Color(hex: activeTheme.colors?.accent2 ?? "#8B7FE8") }
    var shell: Color { Color(hex: activeTheme.colors?.shell ?? "#080E18").opacity(activeTheme.alpha?.shell ?? 0.84) }
    var sidebar: Color { Color(hex: activeTheme.colors?.sidebar ?? "#040910").opacity(activeTheme.alpha?.sidebar ?? 0.52) }
    var textColor: Color { Color(hex: activeTheme.colors?.text ?? "#EDF4FD") }
    var isLight: Bool { activeTheme.mode == "light" }
    var dimText: Color { Color(hex: activeTheme.colors?.textDim ?? "#A9BCD2") }
    var card: Color { Color(hex: activeTheme.colors?.card ?? "#FFFFFF").opacity(activeTheme.alpha?.card ?? 0.062) }
    var border: Color { Color(hex: activeTheme.colors?.border ?? "#88B4DC").opacity(activeTheme.alpha?.border ?? 0.17) }
    var sidebarWidth: CGFloat { CGFloat(activeTheme.layout?.sidebarWidth ?? 208) }
    var radiusLg: CGFloat { CGFloat(activeTheme.radius?.lg ?? 14) }
    var glassAlpha: Double { activeTheme.alpha?.glass ?? 1 }
}
