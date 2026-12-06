import Foundation

struct InstalledVersion: Decodable, Identifiable {
    let id: String
    var kind: String = "release"
    var loader: String?
    var inherits: String?
    var mods: Int = 0
    var isolated: Bool = false
    var gameDir: String = ""
    var jarOk: Bool = false
    var missingLibs: Int = 0
    var hasModsDir: Bool = false
}

struct Account: Decodable, Identifiable {
    let id: String
    var type: String = "offline"
    var username: String = ""
    var uuid: String?
    var source: String = ""
    var skinUrl: String?
    var skinVariant: String?
}

struct JavaCandidate: Decodable, Identifiable {
    var id: Int { feature }
    let feature: Int
    var label: String = ""
    var installed: Bool = false
}

struct JavaInstall: Decodable, Identifiable {
    var id: String { path }
    let path: String
    var home: String = ""
    var version: Int = 0
    var vendor: String = ""
    var arch: String = ""
    var source: String = ""
}

struct AppConfig: Decodable {
    var memoryGb: Double = 4
    var javaPath: String = ""
    var lastVersion: String = ""
    var activeAccount: String = ""
    var offlineName: String = ""
    var language: String = "zh-CN"
    var theme: String = "system"
    var glassOpacity: Double = 1
}

struct Bootstrap: Decodable {
    let version: String
    var dataRoot: String = ""
    var gameDir: String = ""
    var os: String = ""
    var arch: String = ""
    var platform: String = ""
    var installed: [InstalledVersion] = []
    var accounts: [Account] = []
    var activeAccount: Account?
    var java: [JavaInstall] = []
    var running: Bool = false
    var config: AppConfig = AppConfig()
    var theme: Theme?
    var translocated: Bool = false
}

struct ServerEntry: Decodable, Identifiable {
    let id: String
    var name: String = ""
    var address: String = ""
    var port: Int = 25565
    var pinned: Bool = false
    var icon: String? = nil
    var lastPingMs: Int? = nil
    var playersOnline: Int? = nil
    var motd: String? = nil
    var updatedAt: Int64 = 0
}

struct ThemeMarketItem: Decodable, Identifiable {
    let id: String
    var name: String = ""
    var author: String = ""
    var description: String = ""
    var mode: String = "dark"
    var swatches: [String] = []
}

struct ThemeMarketIndex: Decodable {
    var version: Int = 1
    var themes: [ThemeMarketItem] = []
}

struct TaskInfo: Decodable, Identifiable {
    var id: String { taskId }
    var taskId: String = ""
    var method: String = ""
    var status: String = ""
    var label: String = ""
    var frac: Double = 0
    var done: UInt64 = 0
    var total: UInt64 = 0
    var error: String = ""
}

struct FrpStatus: Decodable {
    var running: Bool = false
    var pid: Int? = nil
    var binaryInstalled: Bool = false
    var configExists: Bool = false
    var logExists: Bool = false
    var binaryPath: String = ""
}

struct FrpConfig: Decodable {
    var serverAddr: String = ""
    var serverPort: Int = 7000
    var token: String = ""
    var remotePort: Int = 25565
    var localPort: Int = 25565
    var `protocol`: String = "tcp"
}

struct TweakPrefs: Decodable {
    var touchMode: Bool = false
    var virtualKeys: Bool = false
    var lowMemory: Bool = false
    var smartGc: Bool = false
    var prelaunchScript: String = ""
}

struct MemRecommend: Decodable {
    var recommendedGb: Int = 0
    var reason: String = ""
    var modCount: Int = 0
    var systemGb: Int = 0
}

struct UpdateInfo: Decodable {
    var current: String = ""
    var latest: String = ""
    var hasUpdate: Bool = false
    var assetName: String = ""
    var assetUrl: String = ""
    var size: UInt64 = 0
    var pageUrl: String = ""
    var notes: String = ""
}

struct CrashExplain: Decodable {
    var title: String = ""
    var reason: String = ""
    var suggestions: [String] = []
    var excerpt: String = ""
    var source: String = ""
    var at: Int64 = 0
    var code: String = ""
}

struct CleanupItem: Decodable, Identifiable {
    let id: String
    var path: String = ""
    var size: UInt64 = 0
    var kind: String = ""
    var description: String = ""
}

struct TcSnapshot: Decodable {
    var ready: Bool = false
    var preparing: Bool = false
    var prepareText: String = ""
    var error: String? = nil
    var port: Int? = nil
    var version: String = ""
    var easytier: String = ""
    var binaryInstalled: Bool = false
}

struct PackIndex: Decodable {
    var formatVersion: Int = 1
    var game: String = "minecraft"
    var versionId: String = ""
    var name: String = ""
    var summary: String = ""
    var dependencies: [String: String] = [:]
}

struct PackRecord: Decodable, Identifiable {
    var id: String { instanceId }
    var instanceId: String = ""
    var name: String = ""
    var gameVersion: String = ""
    var loader: String = ""
    var loaderVersion: String = ""
    var modCount: Int = 0
}

struct WorldInfo: Decodable, Identifiable {
    let id: String
    var name: String = ""
    var seed: String? = nil
    var dayTime: Int = 0
    var playHours: Double = 0
    var lastPlayed: Int64 = 0
    var sizeBytes: UInt64 = 0
    var hasIcon: Bool = false
    var hasScreenshots: Bool = false
    var path: String = ""
    var parsed: Bool = false
}

struct BackupInfo: Decodable, Identifiable {
    let id: String
    var versionId: String = ""
    var world: String = ""
    var label: String = ""
    var created: Int64 = 0
    var files: Int = 0
    var folder: String = ""
}

struct SearchHit: Decodable, Identifiable {
    var id: String { projectId }
    let projectId: String
    var slug: String = ""
    var title: String = ""
    var description: String = ""
    var author: String = ""
    var iconUrl: String = ""
    var downloads: UInt64 = 0
}

struct SearchResponse: Decodable {
    var hits: [SearchHit] = []
    var total: Int = 0
}

struct InstalledMod: Decodable, Identifiable {
    var id: String { path }
    let path: String
    var fileName: String = ""
    var modId: String = ""
    var name: String = ""
    var version: String = ""
    var size: UInt64 = 0
    var enabled: Bool = true
}

struct RemoteVersion: Decodable, Identifiable {
    let id: String
    var kind: String = "release"
    var url: String = ""
}

struct Theme: Codable {
    var schema: Int = 1
    var id: String?
    var name: String?
    var mode: String?
    var colors: ThemeColors?
    var alpha: ThemeAlpha?
    var radius: ThemeRadius?
    var layout: ThemeLayout?
    var type: ThemeType?
    var effects: ThemeEffects?
}

struct ThemeColors: Codable {
    var accent: String?
    var accent2: String?
    var accentHi: String?
    var ok: String?
    var warn: String?
    var danger: String?
    var shell: String?
    var sidebar: String?
    var card: String?
    var input: String?
    var sheet: String?
    var text: String?
    var textDim: String?
    var textDimmer: String?
    var border: String?
}

struct ThemeAlpha: Codable {
    var shell: Double?
    var sidebar: Double?
    var card: Double?
    var cardHi: Double?
    var input: Double?
    var sheet: Double?
    var border: Double?
    var borderHi: Double?
    var hover: Double?
    var active: Double?
    var glass: Double?
}

struct ThemeRadius: Codable {
    var xl: Double?
    var lg: Double?
    var md: Double?
    var sm: Double?
    var shell: Double?
}

struct ThemeLayout: Codable {
    var sidebarWidth: Double?
    var titlebarHeight: Double?
    var pagePad: Double?
    var cardPad: Double?
    var navHeight: Double?
    var density: Double?
}

struct ThemeType: Codable {
    var sans: String?
    var mono: String?
}

struct ThemeEffects: Codable {
    var shadow: String?
    var shadowPop: String?
    var borderWidth: Double?
}

struct ThemePreset: Identifiable {
    let id: String
    let name: String
    let accent: String
    let accent2: String
    let shell: String
    let sidebar: String
    let text: String
    let mode: String
    let swatches: [String]
}

enum ThemePresets {
    static let all: [ThemePreset] = [
        ThemePreset(id: "liquid-glass", name: "液态玻璃", accent: "#5F9FD6", accent2: "#8B7FE8", shell: "#080E18", sidebar: "#040910", text: "#EDF4FD", mode: "dark", swatches: ["#080E18", "#5F9FD6", "#8B7FE8", "#EDF4FD"]),
        ThemePreset(id: "paper", name: "纸白", accent: "#2F6FED", accent2: "#7C5CE6", shell: "#F7FAFE", sidebar: "#FFFFFF", text: "#222222", mode: "light", swatches: ["#F7FAFE", "#2F6FED", "#7C5CE6", "#222222"]),
        ThemePreset(id: "midnight", name: "午夜", accent: "#38BDF8", accent2: "#818CF8", shell: "#05070B", sidebar: "#03050A", text: "#E5EEF9", mode: "dark", swatches: ["#05070B", "#38BDF8", "#818CF8", "#E5EEF9"]),
        ThemePreset(id: "neon", name: "霓虹", accent: "#F472B6", accent2: "#A78BFA", shell: "#0B0714", sidebar: "#080410", text: "#F5E9FF", mode: "dark", swatches: ["#0B0714", "#F472B6", "#A78BFA", "#F5E9FF"]),
        ThemePreset(id: "forest", name: "森林", accent: "#4ADE80", accent2: "#2DD4BF", shell: "#07110C", sidebar: "#040C08", text: "#E8F5EC", mode: "dark", swatches: ["#07110C", "#4ADE80", "#2DD4BF", "#E8F5EC"]),
        ThemePreset(id: "contrast", name: "高对比", accent: "#FFD400", accent2: "#FFFFFF", shell: "#121212", sidebar: "#121212", text: "#FFFFFF", mode: "dark", swatches: ["#121212", "#FFFFFF", "#FFD400", "#FFFFFF"])
    ]
}


enum LoaderName {
    static func display(_ raw: String?) -> String {
        switch raw {
        case "neoforge": return "NeoForge"
        case "forge": return "Forge"
        case "fabric": return "Fabric"
        case "quilt": return "Quilt"
        default: return "Vanilla"
        }
    }
}
