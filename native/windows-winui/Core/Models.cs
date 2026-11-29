using System.Text.Json.Serialization;

namespace GlassMC.Core;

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
    public int Schema { get; set; }
    public string? Id { get; set; }
    public string? Name { get; set; }
    public string? Mode { get; set; }
}

public sealed record ThemePreset(string Id, string Name, string Accent, string Accent2, string Shell, string Sidebar, string Text, string Mode, string[] Swatches);

public static class ThemePresets
{
    public static readonly ThemePreset[] All =
    {
        new("liquid-glass", "液态玻璃", "#5F9FD6", "#8B7FE8", "#080E18", "#040910", "#EDF4FD", "dark", new[] { "#080E18", "#5F9FD6", "#8B7FE8", "#EDF4FD" }),
        new("paper", "纸白", "#2F6FED", "#7C5CE6", "#F7FAFE", "#FFFFFF", "#101D33", "light", new[] { "#F7FAFE", "#2F6FED", "#7C5CE6", "#101D33" }),
        new("midnight", "午夜", "#38BDF8", "#818CF8", "#05070B", "#03050A", "#E5EEF9", "dark", new[] { "#05070B", "#38BDF8", "#818CF8", "#E5EEF9" }),
        new("neon", "霓虹", "#F472B6", "#A78BFA", "#0B0714", "#080410", "#F5E9FF", "dark", new[] { "#0B0714", "#F472B6", "#A78BFA", "#F5E9FF" }),
        new("forest", "森林", "#4ADE80", "#2DD4BF", "#07110C", "#040C08", "#E8F5EC", "dark", new[] { "#07110C", "#4ADE80", "#2DD4BF", "#E8F5EC" }),
        new("contrast", "高对比", "#FFD400", "#FFFFFF", "#000000", "#000000", "#FFFFFF", "dark", new[] { "#000000", "#FFFFFF", "#FFD400", "#FFFFFF" }),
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
