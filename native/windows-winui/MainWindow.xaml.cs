using System.Text.Json;
using GlassMC.Core;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics;
using Windows.UI;

namespace GlassMC;

public sealed partial class MainWindow : Window
{
    private readonly RpcClient _rpc = new();
    private Bootstrap? _boot;
    private string _selectedVersion = "";
    private ThemePreset _theme = ThemePresets.All[0];
    private bool _running;
    private bool _busy;

    private SolidColorBrush CardBrush => new(Color.FromArgb(12, 255, 255, 255));
    private SolidColorBrush BorderBrush => new(Color.FromArgb(24, 255, 255, 255));
    private SolidColorBrush AccentBrush => new(ParseColor(_theme.Accent));
    private SolidColorBrush DimBrush => new(Color.FromArgb(170, 255, 255, 255));

    public MainWindow()
    {
        InitializeComponent();
        Title = "GlassMC · WinUI 3";
        try { AppWindow.Resize(new SizeInt32(1180, 780)); } catch { }
        try { SystemBackdrop = new MicaBackdrop(); } catch { }
        RootGrid.Loaded += async (_, _) => await StartAsync();
    }

    private static string FindCore()
    {
        var beside = Path.Combine(AppContext.BaseDirectory, "glassmc-core.exe");
        if (File.Exists(beside)) return beside;
        var dev = Path.Combine(Directory.GetCurrentDirectory(), "src-tauri", "target", "debug", "glassmc.exe");
        if (File.Exists(dev)) return dev;
        return "glassmc.exe";
    }

    private async Task StartAsync()
    {
        try
        {
            _rpc.Start(FindCore());
            var boot = await _rpc.CallAsync<Bootstrap>("bootstrap");
            Ui(() => ApplyBoot(boot));
        }
        catch (Exception ex)
        {
            Ui(() => RenderError(ex.Message));
        }
    }

    private void ApplyBoot(Bootstrap boot)
    {
        _boot = boot;
        _selectedVersion = string.IsNullOrWhiteSpace(boot.Config.LastVersion)
            ? (boot.Installed.FirstOrDefault()?.Id ?? "")
            : boot.Config.LastVersion;
        _running = boot.Running;
        if (boot.Theme?.Id is { } id && ThemePresets.All.FirstOrDefault(p => p.Id == id) is { } preset) _theme = preset;
        AccountName.Text = boot.ActiveAccount?.Username ?? "—";
        AccountType.Text = boot.ActiveAccount?.Type == "offline" ? "离线账号" : boot.ActiveAccount?.Type ?? "—";
        if (Nav.SelectedItem == null && Nav.MenuItems.Count > 0) Nav.SelectedItem = Nav.MenuItems[0];
        else RenderPage();
    }

    private void Nav_SelectionChanged(NavigationView sender, NavigationViewSelectionChangedEventArgs args)
    {
        RenderPage();
    }

    private string CurrentPage => (Nav.SelectedItem as NavigationViewItem)?.Tag as string ?? "home";

    private void RenderPage()
    {
        if (_boot == null) return;
        PageHost.Children.Clear();
        switch (CurrentPage)
        {
            case "versions": RenderVersions(); break;
            case "accounts": RenderAccounts(); break;
            case "settings": RenderSettings(); break;
            case "theme": RenderTheme(); break;
            default: RenderHome(); break;
        }
    }

    private void RenderError(string message)
    {
        PageHost.Children.Clear();
        PageHost.Children.Add(Text("核心连接失败", 20, true));
        PageHost.Children.Add(Text(message, 12, false, DimBrush));
    }

    private TextBlock Text(string text, double size, bool bold = false, Brush? brush = null) => new()
    {
        Text = text,
        FontSize = size,
        FontWeight = bold ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
        Foreground = brush ?? new SolidColorBrush(Color.FromArgb(240, 240, 246, 255)),
        TextWrapping = TextWrapping.Wrap,
    };

    private Border Card(UIElement child) => new()
    {
        Padding = new Thickness(16, 14, 16, 14),
        CornerRadius = new CornerRadius(14),
        Background = CardBrush,
        BorderBrush = BorderBrush,
        BorderThickness = new Thickness(1),
        Child = child,
    };

    private Button AccentButton(string text, RoutedEventHandler click)
    {
        var b = new Button
        {
            Content = text,
            Background = AccentBrush,
            Foreground = new SolidColorBrush(Colors.White),
            BorderThickness = new Thickness(0),
            Padding = new Thickness(16, 8, 16, 8),
            CornerRadius = new CornerRadius(9),
        };
        b.Click += click;
        return b;
    }

    private void RenderHome()
    {
        var b = _boot!;
        var hero = new StackPanel { Spacing = 6 };
        hero.Children.Add(Text("READY TO LAUNCH", 10, true, new SolidColorBrush(ParseColor(_theme.Accent))));
        hero.Children.Add(Text(string.IsNullOrEmpty(_selectedVersion) ? "选一个版本开始" : _selectedVersion, 28, true));
        var v = b.Installed.FirstOrDefault(x => x.Id == _selectedVersion);
        if (v != null)
            hero.Children.Add(Text($"{LoaderName.Display(v.Loader)} · {v.Mods} 个模组 · {(v.MissingLibs == 0 ? "依赖完整" : $"缺 {v.MissingLibs} 个库")}", 11, false, DimBrush));
        var launch = AccentButton(_busy ? "处理中…" : "启动游戏", async (_, _) => await LaunchAsync());
        launch.IsEnabled = !_busy && !string.IsNullOrEmpty(_selectedVersion);
        hero.Children.Add(launch);
        PageHost.Children.Add(Card(hero));

        var stats = new Grid { ColumnSpacing = 12 };
        for (int i = 0; i < 4; i++) stats.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        var mods = b.Installed.Sum(x => x.Mods);
        var values = new[] { ($"{b.Installed.Count}", "已装版本"), ($"{mods}", "模组总数"), ($"{b.Java.Count}", "可用 Java"), ($"{(int)b.Config.MemoryGb} GB", "分配内存") };
        for (int i = 0; i < values.Length; i++)
        {
            var box = new StackPanel { Spacing = 3 };
            box.Children.Add(Text(values[i].Item1, 23, true));
            box.Children.Add(Text(values[i].Item2, 11, false, DimBrush));
            var card = Card(box);
            Grid.SetColumn(card, i);
            stats.Children.Add(card);
        }
        PageHost.Children.Add(stats);

        var logStack = new StackPanel { Spacing = 7 };
        logStack.Children.Add(Text("启动日志 · game-latest.log", 12, true));
        var log = new TextBox
        {
            Text = string.IsNullOrEmpty(_logText) ? "还没有启动日志。" : _logText,
            IsReadOnly = true,
            AcceptsReturn = true,
            TextWrapping = TextWrapping.NoWrap,
            FontFamily = new FontFamily("Consolas"),
            FontSize = 10.5,
            Height = 170,
            Background = new SolidColorBrush(Color.FromArgb(90, 0, 0, 0)),
            BorderThickness = new Thickness(0),
        };
        logStack.Children.Add(log);
        PageHost.Children.Add(Card(logStack));
    }

    private string _logText = "";

    private async Task RefreshLogAsync()
    {
        try
        {
            var result = await _rpc.CallAsync("read_log", new Dictionary<string, object> { ["lines"] = 240 });
            _logText = result.TryGetProperty("text", out var t) ? t.GetString() ?? "" : "";
        }
        catch { }
    }

    private void RenderVersions()
    {
        var b = _boot!;
        if (b.Installed.Count == 0)
        {
            PageHost.Children.Add(Card(Text("还没有安装任何版本。", 12, false, DimBrush)));
            return;
        }
        foreach (var v in b.Installed)
        {
            var grid = new Grid { ColumnSpacing = 10 };
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var info = new StackPanel { Spacing = 2 };
            info.Children.Add(Text(v.Id, 13, true));
            info.Children.Add(Text($"{LoaderName.Display(v.Loader)} · {v.Mods} 模组 · {(v.Isolated ? "隔离实例" : "共享目录")}", 10.5, false, DimBrush));
            grid.Children.Add(info);
            var btn = new Button { Content = v.Id == _selectedVersion ? "已选择" : "选择", Tag = v.Id };
            btn.Click += (_, _) => { _selectedVersion = v.Id; RenderPage(); _ = SaveVersionAsync(v.Id); };
            Grid.SetColumn(btn, 1);
            grid.Children.Add(btn);
            PageHost.Children.Add(Card(grid));
        }
    }

    private async Task SaveVersionAsync(string id)
    {
        try { await _rpc.CallAsync("save_config", new Dictionary<string, object> { ["patch"] = new Dictionary<string, object> { ["lastVersion"] = id } }); } catch { }
    }

    private void RenderAccounts()
    {
        var b = _boot!;
        var addRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var nameBox = new TextBox { PlaceholderText = "玩家名", Text = b.Config.OfflineName, Width = 200 };
        var add = new Button { Content = "添加离线账号" };
        add.Click += async (_, _) =>
        {
            var name = nameBox.Text.Trim();
            if (string.IsNullOrEmpty(name)) return;
            try { await _rpc.CallAsync("add_offline_account", new Dictionary<string, object> { ["name"] = name }); await StartAsync(); }
            catch (Exception ex) { PageHost.Children.Add(Text($"添加失败：{ex.Message}", 11, false, new SolidColorBrush(Colors.OrangeRed))); }
        };
        addRow.Children.Add(nameBox);
        addRow.Children.Add(add);
        PageHost.Children.Add(Card(addRow));

        foreach (var a in b.Accounts)
        {
            var row = new Grid { ColumnSpacing = 10 };
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var info = new StackPanel { Spacing = 2 };
            info.Children.Add(Text(a.Username, 13, true));
            info.Children.Add(Text(a.Type == "offline" ? "离线" : a.Type, 10.5, false, DimBrush));
            row.Children.Add(info);
            if (b.ActiveAccount?.Id == a.Id)
            {
                var cur = Text("当前", 10, true, AccentBrush);
                Grid.SetColumn(cur, 1);
                row.Children.Add(cur);
            }
            else
            {
                var btn = new Button { Content = "切换", Tag = a.Id };
                btn.Click += async (_, _) =>
                {
                    try { await _rpc.CallAsync("set_active_account", new Dictionary<string, object> { ["id"] = a.Id }); await StartAsync(); } catch { }
                };
                Grid.SetColumn(btn, 1);
                row.Children.Add(btn);
            }
            PageHost.Children.Add(Card(row));
        }
    }

    private void RenderSettings()
    {
        var b = _boot!;
        var info = new StackPanel { Spacing = 4 };
        info.Children.Add(Text("运行环境", 12, true));
        info.Children.Add(Text($"平台：{b.Platform} · {b.Arch}", 11, false, DimBrush));
        info.Children.Add(Text($"数据目录：{b.DataRoot}", 10.5, false, DimBrush));
        info.Children.Add(Text($"游戏目录：{b.GameDir}", 10.5, false, DimBrush));
        PageHost.Children.Add(Card(info));

        var mem = new StackPanel { Spacing = 6 };
        var memText = Text($"内存：{(int)b.Config.MemoryGb} GB", 12, true);
        mem.Children.Add(memText);
        var slider = new Slider { Minimum = 1, Maximum = 32, Value = b.Config.MemoryGb, StepFrequency = 1, Width = 360 };
        slider.ValueChanged += (_, e) => memText.Text = $"内存：{(int)e.NewValue} GB";
        slider.PointerCaptureLost += async (_, _) =>
        {
            try { await _rpc.CallAsync("save_config", new Dictionary<string, object> { ["patch"] = new Dictionary<string, object> { ["memoryGb"] = slider.Value } }); } catch { }
        };
        mem.Children.Add(slider);
        PageHost.Children.Add(Card(mem));

        var java = new StackPanel { Spacing = 4 };
        java.Children.Add(Text("Java 运行时", 12, true));
        if (b.Java.Count == 0) java.Children.Add(Text("未检测到 Java", 11, false, DimBrush));
        foreach (var j in b.Java) java.Children.Add(Text($"Java {j.Version} · {j.Vendor} · {j.Arch}", 10.5, false, DimBrush));
        PageHost.Children.Add(Card(java));
    }

    private void RenderTheme()
    {
        PageHost.Children.Add(Card(Text("首期先接主题预设；完整令牌、元素点选与 CSS 会继续接到共享主题规范。", 11, false, DimBrush)));
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        foreach (var p in ThemePresets.All)
        {
            var content = new StackPanel { Spacing = 4 };
            content.Children.Add(Text(p.Name, 12, true));
            content.Children.Add(Text(p.Mode == "light" ? "浅色" : "深色", 10, false, DimBrush));
            var b = new Button { Content = content, Tag = p.Id };
            b.Click += async (_, _) => await ApplyThemeAsync(p);
            row.Children.Add(b);
        }
        PageHost.Children.Add(Card(row));
    }

    private async Task ApplyThemeAsync(ThemePreset p)
    {
        _theme = p;
        var theme = new Dictionary<string, object>
        {
            ["schema"] = 1, ["id"] = p.Id, ["name"] = p.Name, ["mode"] = p.Mode,
            ["colors"] = new Dictionary<string, object>
            {
                ["accent"] = p.Accent, ["accent2"] = p.Accent2, ["accentHi"] = p.Accent,
                ["shell"] = p.Shell, ["sidebar"] = p.Sidebar, ["text"] = p.Text,
                ["textDim"] = p.Text, ["textDimmer"] = p.Text, ["card"] = "#FFFFFF",
                ["input"] = "#FFFFFF", ["sheet"] = p.Shell, ["border"] = p.Accent
            },
            ["alpha"] = new Dictionary<string, object> { ["shell"] = 0.9, ["sidebar"] = 0.7, ["card"] = 0.07, ["cardHi"] = 0.12, ["input"] = 0.06, ["sheet"] = 0.97, ["border"] = 0.25, ["borderHi"] = 0.5, ["hover"] = 0.06, ["active"] = 0.2, ["glass"] = 1 },
            ["overrides"] = Array.Empty<object>(), ["customCss"] = ""
        };
        try { await _rpc.CallAsync("theme_save", new Dictionary<string, object> { ["theme"] = theme }); } catch { }
        RootGrid.RequestedTheme = p.Mode == "light" ? ElementTheme.Light : ElementTheme.Dark;
        RenderPage();
    }

    private async Task LaunchAsync()
    {
        if (_busy || string.IsNullOrEmpty(_selectedVersion)) return;
        _busy = true;
        RenderPage();
        try
        {
            var result = await _rpc.CallAsync("launch", new Dictionary<string, object> { ["versionId"] = _selectedVersion });
            _running = true;
            await RefreshLogAsync();
        }
        catch (Exception ex)
        {
            PageHost.Children.Add(Text($"启动失败：{ex.Message}", 11, false, new SolidColorBrush(Colors.OrangeRed)));
        }
        finally
        {
            _busy = false;
            RenderPage();
        }
    }

    private void Ui(Action action) => DispatcherQueue.TryEnqueue(() => action());

    private static Color ParseColor(string hex)
    {
        var s = hex.TrimStart('#');
        if (s.Length == 3) s = string.Concat(s.Select(c => $"{c}{c}"));
        if (s.Length != 6 || !uint.TryParse(s, System.Globalization.NumberStyles.HexNumber, null, out var v))
            return Color.FromArgb(255, 95, 159, 214);
        return Color.FromArgb(255, (byte)(v >> 16), (byte)(v >> 8), (byte)v);
    }
}
