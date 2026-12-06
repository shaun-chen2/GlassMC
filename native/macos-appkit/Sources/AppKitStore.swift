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
    var activeTheme: Theme = AppKitStore.defaultTheme()

    var onChange: (() -> Void)?
    var onPreview: (() -> Void)?
    var remoteVersions: [RemoteVersion] = []
    var remoteLoading = false
    var installTask: String?
    var installProgress: Double = 0
    var installLabel = ""
    var javaCandidates: [JavaCandidate] = []
    var remoteQuery = ""
    var remoteLimit = 80
    var loaderKind = "fabric"
    var loaderGame = ""
    var loaderVersions: [String] = []
    var loaderVersion = ""
    var loaderLoading = false
    var mods: [InstalledMod] = []
    var modsVersion = ""
    var modsLoading = false
    var mrQuery = ""
    var mrHits: [SearchHit] = []
    var mrTotal = 0
    var mrLoading = false
    var mrGame = ""
    var mrLoader = "fabric"
    var saves: [WorldInfo] = []
    var backups: [BackupInfo] = []
    var savesVersion = ""
    var savesLoading = false
    var packPath = ""
    var packInfo: PackIndex?
    var packs: [PackRecord] = []
    var packsLoaded = false
    var packsLoading = false
    var crash: CrashExplain?
    var cleanup: [CleanupItem] = []
    var tc: TcSnapshot?
    var tcBusy = false
    var tcRoom = ""
    var servers: [ServerEntry] = []
    var onlineLoaded = false
    var serversLoaded = false
    var diagLoaded = false
    var frpStatus: FrpStatus?
    var frpConfig = FrpConfig()
    var tweaks: TweakPrefs?
    var memRec: MemRecommend?
    var updateInfo: UpdateInfo?
    var shareText = ""
    var tasks: [TaskInfo] = []
    var extraLoaded = false

    var filteredRemote: [RemoteVersion] {
        let q = remoteQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = q.isEmpty ? remoteVersions : remoteVersions.filter { $0.id.lowercased().contains(q) }
        return Array(list.prefix(remoteLimit))
    }
    private let rpc: RPCClient
    private var pollTimer: Timer?

    init() {
        rpc = RPCClient(corePath: AppKitStore.findCore())
        rpc.onNotification = { [weak self] note in
            guard let self = self else { return }
            let method = note["method"] as? String ?? ""
            let p = note["params"] as? [String: Any] ?? [:]
            DispatchQueue.main.async { self.handleTask(method, p) }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.rpc.call("game_status") { result in
                guard case .success(let any) = result,
                      let d = any as? [String: Any], let run = d["running"] as? Bool,
                      run != self.running else { return }
                self.running = run
                self.changed()
            }
        }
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

    func changed() {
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
                    if self.mrGame.isEmpty { self.mrGame = self.selectedVersion }
                    if self.loaderGame.isEmpty { self.loaderGame = self.selectedVersion }
                    if self.loaderGame.isEmpty { self.loaderGame = b.installed.first?.id ?? "" }
                    self.memoryGB = max(1, b.config.memoryGb)
                    self.running = b.running
                    self.status = b.translocated ? "从下载目录运行，首次启动会较慢" : "核心已连接"
                    if let t = b.theme { self.themeFrom(t) }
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

    func loadRemote() {
        guard !remoteLoading, remoteVersions.isEmpty else { return }
        remoteLoading = true
        rpc.call("versions_remote", ["includeSnapshots": false], timeout: 90) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.remoteLoading = false
                if case .success(let any) = result,
                   let list = try? decodeJSON(any, [RemoteVersion].self) {
                    self.remoteVersions = list
                    self.changed()
                }
            }
        }
    }

    func loadMoreRemote() { remoteLimit += 80 }

    func loadLoaderVersions() {
        guard !loaderGame.isEmpty, !loaderLoading else { return }
        loaderLoading = true
        rpc.call("loader_versions", ["kind": loaderKind, "game": loaderGame], timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.loaderLoading = false
                if case .success(let any) = result {
                    self.loaderVersions = (try? decodeJSON(any, [String].self)) ?? []
                    self.loaderVersion = self.loaderVersions.first ?? ""
                }
                self.changed()
            }
        }
    }

    func installLoader() {
        guard installTask == nil, !loaderGame.isEmpty, !loaderVersion.isEmpty else { return }
        installProgress = 0
        installLabel = "准备安装 \(loaderKind) \(loaderVersion)"
        rpc.call("loader_install_start", ["kind": loaderKind, "game": loaderGame, "loaderVersion": loaderVersion], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                }
                self.changed()
            }
        }
    }

    func removeJava(_ feature: Int) {
        rpc.call("java_remove", ["feature": feature]) { [weak self] _ in
            DispatchQueue.main.async { self?.start() }
        }
    }

    func deleteVersion(_ id: String) {
        rpc.call("version_delete", ["versionId": id]) { [weak self] _ in
            DispatchQueue.main.async { self?.start() }
        }
    }

    func loadMods() {
        guard !modsLoading else { return }
        modsLoading = true
        rpc.call("mods_scan", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.modsLoading = false
                if case .success(let any) = result, let list = try? decodeJSON(any, [InstalledMod].self) {
                    self.mods = list
                    self.modsVersion = self.selectedVersion
                    self.changed()
                }
            }
        }
    }

    func searchMods() {
        guard !mrLoading else { return }
        mrLoading = true
        rpc.call("modrinth_search", ["query": mrQuery, "game": mrGame, "loader": mrLoader, "offset": 0], timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.mrLoading = false
                if case .success(let any) = result, let r = try? decodeJSON(any, SearchResponse.self) {
                    self.mrHits = r.hits
                    self.mrTotal = r.total
                }
                self.changed()
            }
        }
    }

    func installMod(_ hit: SearchHit) {
        guard installTask == nil else { return }
        installProgress = 0
        installLabel = "准备安装 \(hit.title)"
        rpc.call("modrinth_install_start", [
            "versionId": selectedVersion, "projectId": hit.projectId,
            "game": mrGame, "loader": mrLoader, "includeOptional": false
        ], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                }
                self.changed()
            }
        }
    }

    func loadExtras() {
        if extraLoaded { return }
        extraLoaded = true
        rpc.call("frp_status") { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r { self?.frpStatus = try? decodeJSON(any, FrpStatus.self); self?.changed() } }
        }
        rpc.call("frp_config_get") { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r, let c = try? decodeJSON(any, FrpConfig.self) { self?.frpConfig = c; self?.changed() } }
        }
        rpc.call("tweaks_get") { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r { self?.tweaks = try? decodeJSON(any, TweakPrefs.self); self?.changed() } }
        }
        rpc.call("memory_recommend", ["versionId": selectedVersion]) { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r { self?.memRec = try? decodeJSON(any, MemRecommend.self); self?.changed() } }
        }
        rpc.call("community_share_text", ["versionId": selectedVersion]) { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r, let d = any as? [String: Any] { self?.shareText = d["text"] as? String ?? ""; self?.changed() } }
        }
        rpc.call("update_check", timeout: 60) { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r { self?.updateInfo = try? decodeJSON(any, UpdateInfo.self); self?.changed() } }
        }
        rpc.call("tasks_list") { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r, let l = try? decodeJSON(any, [TaskInfo].self) { self?.tasks = l; self?.changed() } }
        }
    }

    func saveFrp() {
        let c = frpConfig
        rpc.call("frp_config_save", ["config": ["serverAddr": c.serverAddr, "serverPort": c.serverPort, "token": c.token, "remotePort": c.remotePort, "localPort": c.localPort, "protocol": c.`protocol`]]) { [weak self] _ in
            DispatchQueue.main.async { self?.extraLoaded = false; self?.loadExtras() }
        }
    }

    func frpStart() { rpc.call("frp_start") { [weak self] _ in DispatchQueue.main.async { self?.extraLoaded = false; self?.loadExtras() } } }
    func frpStop() { rpc.call("frp_stop") { [weak self] _ in DispatchQueue.main.async { self?.extraLoaded = false; self?.loadExtras() } } }
    func checkUpdate() { rpc.call("update_check", timeout: 60) { [weak self] r in DispatchQueue.main.async { if case .success(let any) = r { self?.updateInfo = try? decodeJSON(any, UpdateInfo.self); self?.changed() } } } }

    func setTweak(_ key: String, _ value: Any) {
        rpc.call("tweaks_set", ["patch": [key: value]]) { [weak self] r in
            DispatchQueue.main.async { if case .success(let any) = r { self?.tweaks = try? decodeJSON(any, TweakPrefs.self); self?.changed() } }
        }
    }

    func cancelTask(_ id: String) {
        rpc.call("tasks_cancel", ["taskId": id]) { [weak self] _ in DispatchQueue.main.async { self?.extraLoaded = false; self?.loadExtras() } }
    }

    func loadDiagnostics() {
        rpc.call("diagnostics_crash", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result { self.crash = try? decodeJSON(any, CrashExplain.self); self.diagLoaded = true; self.changed() }
            }
        }
        rpc.call("diagnostics_cleanup_scan", ["versionId": selectedVersion]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [CleanupItem].self) {
                    self.cleanup = list; self.diagLoaded = true; self.changed()
                }
            }
        }
    }

    func exportLogs() {
        rpc.call("diagnostics_logs_export", ["versionId": selectedVersion], timeout: 120) { [weak self] result in
            DispatchQueue.main.async {
                if case .success(let any) = result, let d = any as? [String: Any], let p = d["path"] as? String {
                    self?.status = "日志已导出：\(p)"
                }
            }
        }
    }

    func loadOnline() {
        rpc.call("tc_snapshot") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result { self.tc = try? decodeJSON(any, TcSnapshot.self); self.onlineLoaded = true; self.changed() }
            }
        }
    }

    func tcRefresh() {
        tcBusy = true
        rpc.call("tc_refresh", timeout: 300) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func tcCreateRoom() {
        tcBusy = true
        let player = boot?.activeAccount?.username ?? "Player"
        rpc.call("tc_create_room", ["player": player], timeout: 60) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func tcJoinRoom(_ room: String) {
        tcBusy = true
        let player = boot?.activeAccount?.username ?? "Player"
        rpc.call("tc_join_room", ["room": room, "player": player], timeout: 60) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func tcLeave() {
        tcBusy = true
        rpc.call("tc_leave", timeout: 30) { [weak self] _ in
            DispatchQueue.main.async { self?.tcBusy = false; self?.loadOnline() }
        }
    }

    func loadServers() {
        rpc.call("servers_list") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [ServerEntry].self) {
                    self.servers = list; self.changed()
                }
            }
        }
    }

    func removeServer(_ id: String) {
        rpc.call("servers_remove", ["id": id]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [ServerEntry].self) {
                    self.servers = list; self.serversLoaded = true; self.changed()
                }
            }
        }
    }

    func pingServers() {
        rpc.call("servers_ping_all", timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [ServerEntry].self) {
                    self.servers = list; self.serversLoaded = true; self.changed()
                }
            }
        }
    }

    func inspectPack() {
        guard !packPath.isEmpty else { return }
        rpc.call("modpack_inspect", ["path": packPath], timeout: 60) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let info = try? decodeJSON(any, PackIndex.self) {
                    self.packInfo = info
                    self.changed()
                }
            }
        }
    }

    func importPack() {
        guard installTask == nil, !packPath.isEmpty else { return }
        installProgress = 0
        installLabel = "准备导入整合包"
        rpc.call("modpack_import_start", ["path": packPath], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                }
                self.changed()
            }
        }
    }

    func loadPacks() {
        guard !packsLoading else { return }
        packsLoading = true
        rpc.call("modpack_list") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.packsLoading = false
                if case .success(let any) = result, let list = try? decodeJSON(any, [PackRecord].self) {
                    self.packs = list
                    self.packsLoaded = true
                    self.changed()
                }
            }
        }
    }

    func exportPack() {
        guard !selectedVersion.isEmpty else { return }
        let dest = NSString(string: "~/Downloads/\(selectedVersion).mrpack").expandingTildeInPath
        rpc.call("modpack_export", ["versionId": selectedVersion, "destination": dest, "name": selectedVersion, "summary": "GlassMC 导出"], timeout: 300) { [weak self] _ in
            DispatchQueue.main.async { self?.loadPacks() }
        }
    }

    func loadSaves() {
        guard !savesLoading else { return }
        savesLoading = true
        let v = selectedVersion
        rpc.call("saves_list", ["versionId": v]) { [weak self] result in
            guard let self = self else { return }
            if case .success(let any) = result, let list = try? decodeJSON(any, [WorldInfo].self) {
                self.saves = list
            }
            self.rpc.call("saves_list_backups", ["versionId": v]) { [weak self] result2 in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if case .success(let any) = result2, let list = try? decodeJSON(any, [BackupInfo].self) {
                        self.backups = list
                    }
                    self.savesLoading = false
                    self.savesVersion = v
                    self.changed()
                }
            }
        }
    }

    func backupWorld(_ world: WorldInfo) {
        busy = true
        rpc.call("saves_backup", ["versionId": selectedVersion, "saveId": world.id, "label": world.name], timeout: 300) { [weak self] _ in
            DispatchQueue.main.async { self?.busy = false; self?.loadSaves() }
        }
    }

    func restoreBackup(_ b: BackupInfo) {
        busy = true
        rpc.call("saves_restore", ["versionId": selectedVersion, "backupId": b.id], timeout: 300) { [weak self] _ in
            DispatchQueue.main.async { self?.busy = false; self?.loadSaves() }
        }
    }

    func deleteBackup(_ b: BackupInfo) {
        rpc.call("saves_delete_backup", ["backupId": b.id]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadSaves() }
        }
    }

    func toggleMod(_ mod: InstalledMod, enabled: Bool) {
        rpc.call("mods_toggle", ["path": mod.path, "enabled": enabled]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadMods() }
        }
    }

    func deleteMod(_ mod: InstalledMod) {
        rpc.call("mods_delete", ["path": mod.path]) { [weak self] _ in
            DispatchQueue.main.async { self?.loadMods() }
        }
    }

    func loadJavaCandidates() {
        guard javaCandidates.isEmpty else { return }
        rpc.call("java_candidates") { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let list = try? decodeJSON(any, [JavaCandidate].self) {
                    self.javaCandidates = list
                    self.changed()
                }
            }
        }
    }

    func installJava(_ feature: Int) {
        guard installTask == nil else { return }
        installProgress = 0
        installLabel = "准备安装 Java \(feature)"
        rpc.call("java_install_start", ["feature": feature], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result, let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                    self.changed()
                }
            }
        }
    }

    func install(_ id: String) {
        guard installTask == nil, !id.isEmpty else { return }
        installProgress = 0
        installLabel = "准备安装 \(id)"
        rpc.call("install_start", ["versionId": id], timeout: 30) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if case .success(let any) = result,
                   let d = any as? [String: Any], let tid = d["taskId"] as? String {
                    self.installTask = tid
                    self.changed()
                }
            }
        }
    }

    func cancelInstall() {
        guard let tid = installTask else { return }
        rpc.call("tasks_cancel", ["taskId": tid]) { _ in }
    }

    private func handleTask(_ method: String, _ p: [String: Any]) {
        guard let tid = p["taskId"] as? String, tid == installTask else { return }
        switch method {
        case "task.progress":
            installProgress = p["frac"] as? Double ?? installProgress
            installLabel = p["label"] as? String ?? installLabel
            onPreview?()
        case "task.done":
            installProgress = 1
            installLabel = "安装完成"
            installTask = nil
            packsLoaded = false
            loadPacks()
            self.start()
        case "task.error":
            installLabel = "安装失败：\(p["message"] as? String ?? "未知错误")"
            installTask = nil
            changed()
        default: break
        }
    }

    func applyTheme(_ p: ThemePreset) {
        theme = p
        saveTheme(AppKitStore.theme(from: p))
    }

    /// 主题页控件实时预览：不重建页面，只通知主窗口刷新颜色。
    func previewTheme(_ t: Theme) {
        activeTheme = t
        if let id = t.id, let p = ThemePresets.all.first(where: { $0.id == id }) { theme = p }
        onPreview?()
    }

    func saveTheme(_ t: Theme) {
        previewTheme(t)
        guard let data = try? JSONEncoder().encode(t),
              let obj = try? JSONSerialization.jsonObject(with: data) else { return }
        rpc.call("theme_save", ["theme": obj]) { [weak self] result in
            guard let self = self else { return }
            if case .failure(let e) = result { self.status = "主题保存失败：\(e.localizedDescription)" }
            else { self.status = "已保存主题 \(t.name ?? "")" }
            self.changed()
        }
    }

    private func themeFrom(_ t: Theme) {
        activeTheme = t
        if let id = t.id, let p = ThemePresets.all.first(where: { $0.id == id }) { theme = p }
    }

    static func defaultTheme() -> Theme {
        let json = """
        {"schema":1,"id":"liquid-glass","name":"液态玻璃","mode":"dark",
         "colors":{"accent":"#5F9FD6","accent2":"#8B7FE8","accentHi":"#93C7F0","shell":"#080E18","sidebar":"#040910","card":"#FFFFFF","input":"#FFFFFF","sheet":"#0F1621","text":"#EDF4FD","textDim":"#A9BCD2","textDimmer":"#7E92A9","border":"#88B4DC"},
         "alpha":{"shell":0.84,"sidebar":0.52,"card":0.062,"cardHi":0.095,"input":0.055,"sheet":0.97,"border":0.17,"borderHi":0.34,"hover":0.055,"active":0.17,"glass":1},
         "radius":{"xl":18,"lg":14,"md":10,"sm":7,"shell":14},
         "layout":{"sidebarWidth":208,"titlebarHeight":44,"pagePad":18,"cardPad":14,"navHeight":36,"density":1},
         "type":{"sans":"-apple-system","mono":"Menlo"},
         "effects":{"shadow":"0 20px 44px -26px rgba(18,18,18,.95)","shadowPop":"0 26px 70px -28px rgba(18,18,18,.85)","borderWidth":1}}
        """
        return (try? JSONDecoder().decode(Theme.self, from: Data(json.utf8))) ?? Theme()
    }

    static func theme(from p: ThemePreset) -> Theme {
        var t = defaultTheme()
        t.id = p.id; t.name = p.name; t.mode = p.mode
        t.colors?.accent = p.accent; t.colors?.accent2 = p.accent2; t.colors?.accentHi = p.accent
        t.colors?.shell = p.shell; t.colors?.sidebar = p.sidebar; t.colors?.text = p.text
        t.colors?.textDim = p.text; t.colors?.textDimmer = p.text; t.colors?.border = p.accent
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

    // 颜色
    var accent: NSColor { NSColor(hex: activeTheme.colors?.accent ?? "#5F9FD6") }
    var accent2: NSColor { NSColor(hex: activeTheme.colors?.accent2 ?? "#8B7FE8") }
    var shellColor: NSColor { NSColor(hex: activeTheme.colors?.shell ?? "#080E18").withAlphaComponent(activeTheme.alpha?.shell ?? 0.84) }
    var sidebarColor: NSColor { NSColor(hex: activeTheme.colors?.sidebar ?? "#040910").withAlphaComponent(activeTheme.alpha?.sidebar ?? 0.52) }
    var textColor: NSColor { NSColor(hex: activeTheme.colors?.text ?? "#EDF4FD") }
    var dimColor: NSColor { NSColor(hex: activeTheme.colors?.textDim ?? "#A9BCD2") }
    var cardColor: NSColor { NSColor(hex: activeTheme.colors?.card ?? "#FFFFFF").withAlphaComponent(activeTheme.alpha?.card ?? 0.062) }
    var borderColor: NSColor { NSColor(hex: activeTheme.colors?.border ?? "#88B4DC").withAlphaComponent(activeTheme.alpha?.border ?? 0.17) }
    var isLight: Bool { activeTheme.mode == "light" }
    var sidebarWidth: CGFloat { CGFloat(activeTheme.layout?.sidebarWidth ?? 208) }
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
