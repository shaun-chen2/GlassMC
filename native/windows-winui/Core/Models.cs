using System.Text.Json.Serialization;

namespace GlassMC.Core;

public sealed class FrpStatus
{
    public bool Running { get; set; }
    public int? Pid { get; set; }
    public bool BinaryInstalled { get; set; }
    public bool ConfigExists { get; set; }
    public bool LogExists { get; set; }
    public string BinaryPath { get; set; } = "";
}

public sealed class FrpConfig
{
    public string ServerAddr { get; set; } = "";
    public int ServerPort { get; set; } = 7000;
    public string Token { get; set; } = "";
    public int RemotePort { get; set; } = 25565;
    public int LocalPort { get; set; } = 25565;
    public string Protocol { get; set; } = "tcp";
}

public sealed class TweakPrefs
{
    public bool TouchMode { get; set; }
    public bool VirtualKeys { get; set; }
    public bool LowMemory { get; set; }
    public bool SmartGc { get; set; }
    public string PrelaunchScript { get; set; } = "";
}

public sealed class MemRecommend
{
    public int RecommendedGb { get; set; }
    public string Reason { get; set; } = "";
    public int ModCount { get; set; }
    public int SystemGb { get; set; }
}

public sealed class UpdateInfo
{
    public string Current { get; set; } = "";
    public string Latest { get; set; } = "";
    public bool HasUpdate { get; set; }
    public string AssetName { get; set; } = "";
    public string AssetUrl { get; set; } = "";
    public ulong Size { get; set; }
    public string PageUrl { get; set; } = "";
    public string Notes { get; set; } = "";
}

public sealed class TaskInfo
{
    public string TaskId { get; set; } = "";
    public string Method { get; set; } = "";
    public string Status { get; set; } = "";
    public string Label { get; set; } = "";
    public double Frac { get; set; }
    public ulong Done { get; set; }
    public ulong Total { get; set; }
    public string Error { get; set; } = "";
}

public sealed class CrashExplain
{
    public string Title { get; set; } = "";
    public string Reason { get; set; } = "";
    public List<string> Suggestions { get; set; } = new();
    public string Excerpt { get; set; } = "";
    public string Source { get; set; } = "";
    public long At { get; set; }
    public string Code { get; set; } = "";
}

public sealed class CleanupItem
{
    public string Id { get; set; } = "";
    public string Path { get; set; } = "";
    public ulong Size { get; set; }
    public string Kind { get; set; } = "";
    public string Description { get; set; } = "";
}

public sealed class TcSnapshot
{
    public bool Ready { get; set; }
    public bool Preparing { get; set; }
    public string PrepareText { get; set; } = "";
    public string? Error { get; set; }
    public int? Port { get; set; }
    public string Version { get; set; } = "";
    public string Easytier { get; set; } = "";
    public bool BinaryInstalled { get; set; }
}

public sealed class ServerEntry
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string Address { get; set; } = "";
    public int Port { get; set; }
    public bool Pinned { get; set; }
    public string? Icon { get; set; }
    public long? LastPingMs { get; set; }
    public long? PlayersOnline { get; set; }
    public string? Motd { get; set; }
    public long UpdatedAt { get; set; }
}

public sealed class PackIndex
{
    public int FormatVersion { get; set; } = 1;
    public string Game { get; set; } = "minecraft";
    public string VersionId { get; set; } = "";
    public string Name { get; set; } = "";
    public string Summary { get; set; } = "";
    public Dictionary<string, string> Dependencies { get; set; } = new();
}

public sealed class PackRecord
{
    public string InstanceId { get; set; } = "";
    public string Name { get; set; } = "";
    public string GameVersion { get; set; } = "";
    public string Loader { get; set; } = "";
    public string LoaderVersion { get; set; } = "";
    public int ModCount { get; set; }
}

public sealed class WorldInfo
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string? Seed { get; set; }
    public long DayTime { get; set; }
    public double PlayHours { get; set; }
    public long LastPlayed { get; set; }
    public ulong SizeBytes { get; set; }
    public bool HasIcon { get; set; }
    public bool HasScreenshots { get; set; }
    public string Path { get; set; } = "";
    public bool Parsed { get; set; }
}

public sealed class BackupInfo
{
    public string Id { get; set; } = "";
    public string VersionId { get; set; } = "";
    public string World { get; set; } = "";
    public string Label { get; set; } = "";
    public long Created { get; set; }
    public int Files { get; set; }
    public string Folder { get; set; } = "";
}

public sealed class SearchHit
{
    public string ProjectId { get; set; } = "";
    public string Slug { get; set; } = "";
    public string Title { get; set; } = "";
    public string Description { get; set; } = "";
    public string Author { get; set; } = "";
    public string IconUrl { get; set; } = "";
    public ulong Downloads { get; set; }
}

public sealed class SearchResponse
{
    public List<SearchHit> Hits { get; set; } = new();
    public int Total { get; set; }
}

public sealed class InstalledMod
{
    public string Path { get; set; } = "";
    public string FileName { get; set; } = "";
    public string ModId { get; set; } = "";
    public string Name { get; set; } = "";
    public string Version { get; set; } = "";
    public ulong Size { get; set; }
    public bool Enabled { get; set; } = true;
}

public sealed class RemoteVersion
{
    public string Id { get; set; } = "";
    public string Kind { get; set; } = "release";
    public string Url { get; set; } = "";
}

public sealed class InstalledVersion
{
    public string Id { get; set; } = "";
    public string Kind { get; set; } = "release";
    public string? Loader { get; set; }
    public string? Inherits { get; set; }
    public int Mods { get; set; }
    public bool Isolated { get; set; }
    public string GameDir { get; set; } = "";
    public bool JarOk { get; set; }
    public int MissingLibs { get; set; }
}

public sealed class Account
{
    public string Id { get; set; } = "";
    [JsonPropertyName("type")] public string Type { get; set; } = "offline";
    public string Username { get; set; } = "";
    public string? Uuid { get; set; }
    public string Source { get; set; } = "";
}

public sealed class JavaCandidate
{
    public int Feature { get; set; }
    public string Label { get; set; } = "";
    public bool Installed { get; set; }
}

public sealed class JavaInstall
{
    public string Path { get; set; } = "";
    public string Home { get; set; } = "";
    public int Version { get; set; }
    public string Vendor { get; set; } = "";
    public string Arch { get; set; } = "";
}

public sealed class AppConfig
{
    public double MemoryGb { get; set; } = 4;
    public string JavaPath { get; set; } = "";
    public string LastVersion { get; set; } = "";
    public string ActiveAccount { get; set; } = "";
    public string OfflineName { get; set; } = "";
    public string Language { get; set; } = "zh-CN";
    public string Theme { get; set; } = "system";
}

public sealed class Bootstrap
{
    public string Version { get; set; } = "";
    public string DataRoot { get; set; } = "";
    public string GameDir { get; set; } = "";
    public string Os { get; set; } = "";
    public string Arch { get; set; } = "";
    public string Platform { get; set; } = "";
    public List<InstalledVersion> Installed { get; set; } = new();
    public List<Account> Accounts { get; set; } = new();
    public Account? ActiveAccount { get; set; }
    public List<JavaInstall> Java { get; set; } = new();
    public bool Running { get; set; }
    public AppConfig Config { get; set; } = new();
    public ThemeInfo? Theme { get; set; }
    public bool Translocated { get; set; }
}

public sealed class ThemeInfo
{
    public int Schema { get; set; } = 1;
    public string? Id { get; set; }
    public string? Name { get; set; }
    public string? Mode { get; set; }
    public ThemeColors? Colors { get; set; }
    public ThemeAlpha? Alpha { get; set; }
    public ThemeRadius? Radius { get; set; }
    public ThemeLayout? Layout { get; set; }
    public ThemeEffects? Effects { get; set; }

    public static ThemeInfo Default() => new()
    {
        Schema = 1, Id = "liquid-glass", Name = "液态玻璃", Mode = "dark",
        Colors = new ThemeColors
        {
            Accent = "#5F9FD6", Accent2 = "#8B7FE8", AccentHi = "#93C7F0", Ok = "#4ADE80",
            Warn = "#E5C07B", Danger = "#F87171", Shell = "#080E18", Sidebar = "#040910",
            Card = "#FFFFFF", Input = "#FFFFFF", Sheet = "#0F1621", Text = "#EDF4FD",
            TextDim = "#A9BCD2", TextDimmer = "#7E92A9", Border = "#88B4DC"
        },
        Alpha = new ThemeAlpha { Shell = .84, Sidebar = .52, Card = .062, CardHi = .095, Input = .055, Sheet = .97, Border = .17, BorderHi = .34, Hover = .055, Active = .17, Glass = 1 },
        Radius = new ThemeRadius { Xl = 18, Lg = 14, Md = 10, Sm = 7, Shell = 14 },
        Layout = new ThemeLayout { SidebarWidth = 208, TitlebarHeight = 44, PagePad = 18, CardPad = 14, NavHeight = 36, Density = 1 },
        Effects = new ThemeEffects { Shadow = "0 20px 44px -26px rgba(18,18,18,.95)", ShadowPop = "0 26px 70px -28px rgba(18,18,18,.85)", BorderWidth = 1 }
    };
}

public sealed class ThemeColors
{
    public string? Accent { get; set; }
    public string? Accent2 { get; set; }
    public string? AccentHi { get; set; }
    public string? Ok { get; set; }
    public string? Warn { get; set; }
    public string? Danger { get; set; }
    public string? Shell { get; set; }
    public string? Sidebar { get; set; }
    public string? Card { get; set; }
    public string? Input { get; set; }
    public string? Sheet { get; set; }
    public string? Text { get; set; }
    public string? TextDim { get; set; }
    public string? TextDimmer { get; set; }
    public string? Border { get; set; }
}

public sealed class ThemeAlpha
{
    public double? Shell { get; set; }
    public double? Sidebar { get; set; }
    public double? Card { get; set; }
    public double? CardHi { get; set; }
    public double? Input { get; set; }
    public double? Sheet { get; set; }
    public double? Border { get; set; }
    public double? BorderHi { get; set; }
    public double? Hover { get; set; }
    public double? Active { get; set; }
    public double? Glass { get; set; }
}

public sealed class ThemeRadius
{
    public double? Xl { get; set; }
    public double? Lg { get; set; }
    public double? Md { get; set; }
    public double? Sm { get; set; }
    public double? Shell { get; set; }
}

public sealed class ThemeLayout
{
    public double? SidebarWidth { get; set; }
    public double? TitlebarHeight { get; set; }
    public double? PagePad { get; set; }
    public double? CardPad { get; set; }
    public double? NavHeight { get; set; }
    public double? Density { get; set; }
}

public sealed class ThemeEffects
{
    public string? Shadow { get; set; }
    public string? ShadowPop { get; set; }
    public double? BorderWidth { get; set; }
}

public sealed record ThemePreset(string Id, string Name, string Accent, string Accent2, string Shell, string Sidebar, string Text, string Mode, string[] Swatches);

public static class ThemePresets
{
    public static readonly ThemePreset[] All =
    {
        new("liquid-glass", "液态玻璃", "#5F9FD6", "#8B7FE8", "#080E18", "#040910", "#EDF4FD", "dark", new[] { "#080E18", "#5F9FD6", "#8B7FE8", "#EDF4FD" }),
        new("paper", "纸白", "#2F6FED", "#7C5CE6", "#F7FAFE", "#FFFFFF", "#222222", "light", new[] { "#F7FAFE", "#2F6FED", "#7C5CE6", "#222222" }),
        new("midnight", "午夜", "#38BDF8", "#818CF8", "#05070B", "#03050A", "#E5EEF9", "dark", new[] { "#05070B", "#38BDF8", "#818CF8", "#E5EEF9" }),
        new("neon", "霓虹", "#F472B6", "#A78BFA", "#0B0714", "#080410", "#F5E9FF", "dark", new[] { "#0B0714", "#F472B6", "#A78BFA", "#F5E9FF" }),
        new("forest", "森林", "#4ADE80", "#2DD4BF", "#07110C", "#040C08", "#E8F5EC", "dark", new[] { "#07110C", "#4ADE80", "#2DD4BF", "#E8F5EC" }),
        new("contrast", "高对比", "#FFD400", "#FFFFFF", "#121212", "#121212", "#FFFFFF", "dark", new[] { "#121212", "#FFFFFF", "#FFD400", "#FFFFFF" }),
    };
}

public static class LoaderName
{
    public static string Display(string? raw) => raw switch
    {
        "neoforge" => "NeoForge",
        "forge" => "Forge",
        "fabric" => "Fabric",
        "quilt" => "Quilt",
        _ => "Vanilla"
    };
}
