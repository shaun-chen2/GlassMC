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
    private ThemeInfo _activeTheme = ThemeInfo.Default();
    private readonly List<RemoteVersion> _remote = new();
    private bool _remoteLoading;
    private string? _installTask;
    private double _installProgress;
    private string _installLabel = "";
    private string? _installVersion;
    private string _remoteQuery = "";
    private int _remoteLimit = 80;
    private string _loaderKind = "fabric";
    private string _loaderGame = "";
    private List<string> _loaderVersions = new();
    private string _loaderVersion = "";
    private bool _loaderLoading;
    private List<JavaCandidate> _javaCandidates = new();
    private List<InstalledMod> _mods = new();
    private string _modsVersion = "";
    private bool _modsLoading;
    private List<SearchHit> _mrHits = new();
    private int _mrTotal;
    private bool _mrLoading;
    private string _mrQuery = "";
    private string _mrGame = "";
    private string _mrLoader = "fabric";
    private List<WorldInfo> _saves = new();
    private List<BackupInfo> _backups = new();
    private string _savesVersion = "";
    private bool _savesLoading;
    private string _packPath = "";
    private PackIndex? _packInfo;
    private List<PackRecord> _packs = new();
    private bool _packsLoaded;
    private TcSnapshot? _tc;
    private CrashExplain? _crash;
    private List<CleanupItem> _cleanup = new();
    private List<ServerEntry> _servers = new();
    private string _tcRoom = "";
    private bool _onlineLoaded;
    private bool _diagLoaded;
    private bool _serversLoaded;
    private FrpStatus? _frp;
    private FrpConfig _frpCfg = new();
    private TweakPrefs? _tweaks;
    private MemRecommend? _mem;
    private UpdateInfo? _update;
    private string _share = "";
    private List<TaskInfo> _tasks = new();
    private bool _extrasLoaded;

    private SolidColorBrush CardBrush => new(WithAlpha(ParseColor(_activeTheme.Colors?.Card ?? "#FFFFFF"), _activeTheme.Alpha?.Card ?? 0.062));
    private SolidColorBrush BorderBrush => new(WithAlpha(ParseColor(_activeTheme.Colors?.Border ?? "#88B4DC"), _activeTheme.Alpha?.Border ?? 0.17));
    private SolidColorBrush AccentBrush => new(ParseColor(_activeTheme.Colors?.Accent ?? _theme.Accent));
    private SolidColorBrush DimBrush => new(WithAlpha(ParseColor(_activeTheme.Colors?.TextDim ?? "#A9BCD2"), 0.9));

    public MainWindow()
    {
        InitializeComponent();
        Title = "GlassMC · WinUI 3";
        try { AppWindow.Resize(new SizeInt32(1180, 780)); } catch { }
        try { SystemBackdrop = new MicaBackdrop(); } catch { }
        _rpc.Notification += (method, p) => Ui(() => OnTask(method, p));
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
        if (boot.Theme != null) {
            _activeTheme = boot.Theme;
            if (boot.Theme.Id is { } id && ThemePresets.All.FirstOrDefault(p => p.Id == id) is { } preset) _theme = preset;
        }
        ApplyPreview();
        AccountName.Text = boot.ActiveAccount?.Username ?? "—";
        AccountType.Text = boot.ActiveAccount?.Type == "offline" ? "离线账号" : boot.ActiveAccount?.Type ?? "—";
        if (Nav.SelectedItem == null && Nav.MenuItems.Count > 0) Nav.SelectedItem = Nav.MenuItems[0];
        else RenderPage();
    }

    private void ApplyPreview()
    {
        RootGrid.Background = new SolidColorBrush(WithAlpha(ParseColor(_activeTheme.Colors?.Shell ?? "#080E18"), _activeTheme.Alpha?.Shell ?? 0.84));
        Nav.Background = new SolidColorBrush(WithAlpha(ParseColor(_activeTheme.Colors?.Sidebar ?? "#040910"), _activeTheme.Alpha?.Sidebar ?? 0.52));
    }

    private static Color WithAlpha(Color c, double alpha) =>
        Color.FromArgb((byte)Math.Clamp(alpha * 255, 0, 255), c.R, c.G, c.B);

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
            case "install": RenderInstall(); break;
            case "mods": RenderMods(); break;
            case "saves": RenderSaves(); break;
            case "packs": RenderPacks(); break;
            case "online": RenderOnline(); break;
            case "servers": RenderServers(); break;
            case "diagnostics": RenderDiagnostics(); break;
            case "frp": RenderFrp(); break;
            case "tune": RenderTune(); break;
            case "community": RenderCommunity(); break;
            case "update": RenderUpdate(); break;
            case "tasks": RenderTasks(); break;
            case "about": RenderAbout(); break;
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

    private void RenderInstall()
    {
        var head = new StackPanel { Spacing = 4 };
        head.Children.Add(Text("安装游戏", 18, true));
        head.Children.Add(Text("从官方清单读取正式版；安装由共享核心执行，四端同一套下载与校验。", 10.5, false, DimBrush));
        var actions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var refresh = new Button { Content = "刷新远程版本" };
        refresh.Click += async (_, _) => await LoadRemoteAsync();
        actions.Children.Add(refresh);
        if (_remoteLoading) actions.Children.Add(new ProgressRing { IsActive = true, Width = 20, Height = 20 });
        actions.Children.Add(Text($"{_remote.Count} 个正式版", 10, false, DimBrush));
        head.Children.Add(actions);
        PageHost.Children.Add(Card(head));

        if (_installTask != null || _installProgress > 0)
        {
            var box = new StackPanel { Spacing = 6 };
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            row.Children.Add(Text(_installTask == null ? "安装结束" : "正在安装", 12, true));
            if (_installTask != null)
            {
                var cancel = new Button { Content = "取消" };
                cancel.Click += async (_, _) => await CancelInstallAsync();
                row.Children.Add(cancel);
            }
            box.Children.Add(row);
            box.Children.Add(new ProgressBar { Value = Math.Clamp(_installProgress, 0, 1) * 100, Maximum = 100, Width = 380, HorizontalAlignment = HorizontalAlignment.Left });
            box.Children.Add(Text(_installLabel, 10, false, DimBrush));
            PageHost.Children.Add(Card(box));
        }

        var loader = new StackPanel { Spacing = 6 };
        loader.Children.Add(Text("安装加载器", 12, true));
        var lrow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        var gameBox = new ComboBox { ItemsSource = (_boot?.Installed ?? new List<InstalledVersion>()).Select(x => x.Id).ToList(), SelectedItem = _loaderGame, Width = 150 };
        gameBox.SelectionChanged += (_, _) => { _loaderGame = gameBox.SelectedItem as string ?? ""; _loaderVersions.Clear(); _loaderVersion = ""; };
        lrow.Children.Add(gameBox);
        var kindBox = new ComboBox { ItemsSource = new[] { "fabric", "quilt", "neoforge", "forge" }, SelectedItem = _loaderKind, Width = 120 };
        kindBox.SelectionChanged += (_, _) => { _loaderKind = kindBox.SelectedItem as string ?? "fabric"; _loaderVersions.Clear(); _loaderVersion = ""; };
        lrow.Children.Add(kindBox);
        var query = new Button { Content = _loaderLoading ? "读取中…" : "查询版本", IsEnabled = !_loaderLoading };
        query.Click += async (_, _) => await LoadLoaderVersionsAsync();
        lrow.Children.Add(query);
        loader.Children.Add(lrow);
        if (_loaderVersions.Count > 0)
        {
            var vrow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            var verBox = new ComboBox { ItemsSource = _loaderVersions.ToList(), SelectedItem = _loaderVersion, Width = 180 };
            verBox.SelectionChanged += (_, _) => _loaderVersion = verBox.SelectedItem as string ?? "";
            vrow.Children.Add(verBox);
            var install = new Button { Content = "安装加载器", IsEnabled = _installTask == null };
            install.Click += async (_, _) => await StartLoaderAsync();
            vrow.Children.Add(install);
            loader.Children.Add(vrow);
        }
        PageHost.Children.Add(Card(loader));

        var java = new StackPanel { Spacing = 5 };
        java.Children.Add(Text("Java 运行环境", 12, true));
        if (_boot?.Java is { Count: > 0 } js)
        {
            foreach (var j in js)
            {
                var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                row.Children.Add(Text($"Java {j.Version} · {j.Vendor} · {j.Path}", 10, false, DimBrush));
                var rm = new Button { Content = "移除", Tag = j.Version };
                rm.Click += async (_, _) => await RemoveJavaAsync(j.Version);
                row.Children.Add(rm);
                java.Children.Add(row);
            }
        }
        else java.Children.Add(Text("还没有检测到 Java。", 10, false, DimBrush));
        var jrow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        foreach (var c in _javaCandidates)
        {
            var b = new Button { Content = c.Installed ? $"Java {c.Feature} 已装" : $"安装 Java {c.Feature}", Tag = c.Feature, IsEnabled = !c.Installed && _installTask == null };
            b.Click += async (_, _) => await StartJavaAsync(c.Feature);
            jrow.Children.Add(b);
        }
        java.Children.Add(jrow);
        PageHost.Children.Add(Card(java));

        var list = new StackPanel { Spacing = 4 };
        var listHead = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        listHead.Children.Add(Text("正式版", 12, true));
        var search = new TextBox { PlaceholderText = "搜索版本", Text = _remoteQuery, Width = 160 };
        search.TextChanged += (_, _) => { _remoteQuery = search.Text; RenderPage(); };
        listHead.Children.Add(search);
        list.Children.Add(listHead);
        if (_remote.Count == 0)
        {
            list.Children.Add(Text(_remoteLoading ? "正在读取版本清单…" : "还没有读取清单。", 10.5, false, DimBrush));
            if (!_remoteLoading) _ = LoadRemoteAsync();
        }
        else
        {
            var filtered = _remote.Where(v => string.IsNullOrWhiteSpace(_remoteQuery) || v.Id.Contains(_remoteQuery, StringComparison.OrdinalIgnoreCase)).ToList();
            foreach (var v in filtered.Take(_remoteLimit))
            {
                var row = new Grid { ColumnSpacing = 8 };
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                var info = new StackPanel { Spacing = 1 };
                info.Children.Add(Text(v.Id, 11, true));
                info.Children.Add(Text(v.Kind, 9, false, DimBrush));
                row.Children.Add(info);
                var rowActions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4 };
                if (_boot?.Installed.Any(x => x.Id == v.Id) == true)
                {
                    rowActions.Children.Add(Text("已安装", 9.5, false, DimBrush));
                    var again = new Button { Content = "重装", Tag = v.Id, IsEnabled = _installTask == null };
                    again.Click += async (_, _) => await StartInstallAsync(v.Id);
                    rowActions.Children.Add(again);
                    var del = new Button { Content = "删除", Tag = v.Id, IsEnabled = _installTask == null };
                    del.Click += async (_, _) => await DeleteVersionAsync(v.Id);
                    rowActions.Children.Add(del);
                }
                else
                {
                    var btn = new Button { Content = "安装", Tag = v.Id, IsEnabled = _installTask == null };
                    btn.Click += async (_, _) => await StartInstallAsync(v.Id);
                    rowActions.Children.Add(btn);
                }
                Grid.SetColumn(rowActions, 1); row.Children.Add(rowActions);
                list.Children.Add(row);
            }
            if (filtered.Count > _remoteLimit)
            {
                var more = new Button { Content = "显示更多" };
                more.Click += (_, _) => { _remoteLimit += 80; RenderPage(); };
                list.Children.Add(more);
            }
        }
        PageHost.Children.Add(Card(list));
    }

    private async Task LoadLoaderVersionsAsync()
    {
        if (_loaderLoading || string.IsNullOrEmpty(_loaderGame)) return;
        _loaderLoading = true; RenderPage();
        try
        {
            _loaderVersions = await _rpc.CallAsync<List<string>>("loader_versions", new Dictionary<string, object> { ["kind"] = _loaderKind, ["game"] = _loaderGame }, 60000);
            _loaderVersion = _loaderVersions.FirstOrDefault() ?? "";
        }
        catch (Exception ex) { _installLabel = "加载器版本读取失败：" + ex.Message; }
        _loaderLoading = false; RenderPage();
    }

    private async Task StartLoaderAsync()
    {
        if (_installTask != null || string.IsNullOrEmpty(_loaderVersion)) return;
        _installProgress = 0; _installLabel = $"准备安装 {_loaderKind} {_loaderVersion}";
        try
        {
            var res = await _rpc.CallAsync("loader_install_start", new Dictionary<string, object> { ["kind"] = _loaderKind, ["game"] = _loaderGame, ["loaderVersion"] = _loaderVersion });
            if (res.TryGetProperty("taskId", out var tid)) _installTask = tid.GetString();
            RenderPage();
        }
        catch (Exception ex) { _installLabel = "加载器安装启动失败：" + ex.Message; RenderPage(); }
    }

    private async Task StartJavaAsync(int feature)
    {
        if (_installTask != null) return;
        _installProgress = 0; _installLabel = $"准备安装 Java {feature}";
        try
        {
            var res = await _rpc.CallAsync("java_install_start", new Dictionary<string, object> { ["feature"] = feature });
            if (res.TryGetProperty("taskId", out var tid)) _installTask = tid.GetString();
            RenderPage();
        }
        catch (Exception ex) { _installLabel = "Java 安装启动失败：" + ex.Message; RenderPage(); }
    }

    private async Task RemoveJavaAsync(int feature)
    {
        try { await _rpc.CallAsync("java_remove", new Dictionary<string, object> { ["feature"] = feature }); await StartAsync(); }
        catch (Exception ex) { _installLabel = "Java 移除失败：" + ex.Message; RenderPage(); }
    }

    private async Task DeleteVersionAsync(string id)
    {
        try { await _rpc.CallAsync("version_delete", new Dictionary<string, object> { ["versionId"] = id }); await StartAsync(); }
        catch (Exception ex) { _installLabel = "版本删除失败：" + ex.Message; RenderPage(); }
    }

    private async Task LoadRemoteAsync()
    {
        if (_remoteLoading || _remote.Count > 0) return;
        _remoteLoading = true;
        RenderPage();
        try
        {
            var list = await _rpc.CallAsync<List<RemoteVersion>>("versions_remote", new Dictionary<string, object> { ["includeSnapshots"] = false }, 90000);
            _remote.Clear(); _remote.AddRange(list);
            _javaCandidates = await _rpc.CallAsync<List<JavaCandidate>>("java_candidates", null, 30000);
        }
        catch (Exception ex) { _installLabel = "远程版本读取失败：" + ex.Message; }
        _remoteLoading = false;
        RenderPage();
    }

    private async Task StartInstallAsync(string id)
    {
        if (_installTask != null) return;
        _installProgress = 0; _installLabel = "准备安装 " + id; _installVersion = id;
        try
        {
            var res = await _rpc.CallAsync("install_start", new Dictionary<string, object> { ["versionId"] = id });
            if (res.TryGetProperty("taskId", out var tid)) _installTask = tid.GetString();
            RenderPage();
        }
        catch (Exception ex) { _installLabel = "安装启动失败：" + ex.Message; RenderPage(); }
    }

    private async Task CancelInstallAsync()
    {
        if (_installTask is not { } tid) return;
        try { await _rpc.CallAsync("tasks_cancel", new Dictionary<string, object> { ["taskId"] = tid }); } catch { }
    }

    private void OnTask(string method, JsonElement p)
    {
        if (!p.TryGetProperty("taskId", out var idEl) || idEl.GetString() != _installTask) return;
        if (method == "task.progress")
        {
            if (p.TryGetProperty("frac", out var f) && f.TryGetDouble(out var frac)) _installProgress = frac;
            if (p.TryGetProperty("label", out var l)) _installLabel = l.GetString() ?? _installLabel;
            RenderPage();
        }
        else if (method == "task.done")
        {
            _installProgress = 1; _installLabel = "安装完成"; _installTask = null; _modsVersion = ""; _packsLoaded = false; _ = StartAsync(); RenderPage();
        }
        else if (method == "task.error")
        {
            _installLabel = "安装失败：" + (p.TryGetProperty("message", out var m) ? m.GetString() : "未知错误");
            _installTask = null; RenderPage();
        }
    }

    private void RenderMods()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("模组", 18, true));
        head.Children.Add(Text(_selectedVersion, 10, false, DimBrush));
        var refresh = new Button { Content = "刷新" };
        refresh.Click += async (_, _) => await LoadModsAsync();
        head.Children.Add(refresh);
        PageHost.Children.Add(Card(head));

        var search = new StackPanel { Spacing = 4 };
        search.Children.Add(Text("Modrinth 搜索", 12, true));
        var srow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        var q = new TextBox { PlaceholderText = "搜索模组", Text = _mrQuery, Width = 160 };
        q.TextChanged += (_, _) => _mrQuery = q.Text;
        srow.Children.Add(q);
        var g = new TextBox { PlaceholderText = "游戏版本", Text = string.IsNullOrEmpty(_mrGame) ? _selectedVersion : _mrGame, Width = 100 };
        g.TextChanged += (_, _) => _mrGame = g.Text;
        srow.Children.Add(g);
        var lp = new ComboBox { ItemsSource = new[] { "fabric", "quilt", "neoforge", "forge" }, SelectedItem = _mrLoader, Width = 120 };
        lp.SelectionChanged += (_, _) => _mrLoader = lp.SelectedItem as string ?? "fabric";
        srow.Children.Add(lp);
        var sb = new Button { Content = _mrLoading ? "搜索中…" : "搜索", IsEnabled = !_mrLoading };
        sb.Click += async (_, _) => await SearchModsAsync();
        srow.Children.Add(sb);
        search.Children.Add(srow);
        if (_mrHits.Count > 0)
        {
            search.Children.Add(Text($"找到 {_mrTotal} 个结果", 9.5, false, DimBrush));
            foreach (var hit in _mrHits.Take(6))
            {
                var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
                var info = new StackPanel { Spacing = 1 };
                info.Children.Add(Text(hit.Title, 11, true));
                info.Children.Add(Text(hit.Description, 9.5, false, DimBrush));
                row.Children.Add(info);
                var ib = new Button { Content = "安装", Tag = hit.ProjectId, IsEnabled = _installTask == null && !string.IsNullOrEmpty(_selectedVersion) };
                ib.Click += async (_, _) => await InstallModHitAsync(hit.ProjectId);
                row.Children.Add(ib);
                search.Children.Add(row);
            }
        }
        PageHost.Children.Add(Card(search));

        var list = new StackPanel { Spacing = 4 };
        if (_mods.Count == 0) list.Children.Add(Text("没有模组，或还没读取。", 10.5, false, DimBrush));
        foreach (var mod in _mods)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            var check = new CheckBox { IsChecked = mod.Enabled };
            check.Click += async (_, _) => await ToggleModAsync(mod, check.IsChecked == true);
            row.Children.Add(check);
            var info = new StackPanel { Spacing = 1 };
            info.Children.Add(Text(string.IsNullOrEmpty(mod.Name) ? mod.FileName : mod.Name, 11, true));
            info.Children.Add(Text($"{mod.FileName} · {mod.Version}", 9, false, DimBrush));
            row.Children.Add(info);
            var del = new Button { Content = "删除", Tag = mod.Path };
            del.Click += async (_, _) => await DeleteModAsync(mod.Path);
            row.Children.Add(del);
            list.Children.Add(row);
        }
        PageHost.Children.Add(Card(list));
        if (_modsVersion != (_selectedVersion)) _ = LoadModsAsync();
    }

    private async Task SearchModsAsync()
    {
        if (_mrLoading) return;
        _mrLoading = true; RenderPage();
        try
        {
            var game = string.IsNullOrEmpty(_mrGame) ? _selectedVersion : _mrGame;
            var res = await _rpc.CallAsync<SearchResponse>("modrinth_search", new Dictionary<string, object>
            {
                ["query"] = _mrQuery, ["game"] = game, ["loader"] = _mrLoader, ["offset"] = 0
            }, 60000);
            _mrHits = res.Hits; _mrTotal = res.Total; _mrGame = game;
        }
        catch (Exception ex) { _installLabel = "模组搜索失败：" + ex.Message; }
        _mrLoading = false; RenderPage();
    }

    private async Task InstallModHitAsync(string projectId)
    {
        if (_installTask != null) return;
        _installProgress = 0; _installLabel = "准备安装模组";
        try
        {
            var res = await _rpc.CallAsync("modrinth_install_start", new Dictionary<string, object>
            {
                ["versionId"] = _selectedVersion,
                ["projectId"] = projectId,
                ["game"] = string.IsNullOrEmpty(_mrGame) ? _selectedVersion : _mrGame,
                ["loader"] = _mrLoader,
                ["includeOptional"] = false
            });
            if (res.TryGetProperty("taskId", out var tid)) _installTask = tid.GetString();
            RenderPage();
        }
        catch (Exception ex) { _installLabel = "模组安装启动失败：" + ex.Message; RenderPage(); }
    }

    private async Task LoadModsAsync()
    {
        if (_modsLoading) return;
        _modsLoading = true;
        var version = _selectedVersion;
        try
        {
            _mods = await _rpc.CallAsync<List<InstalledMod>>("mods_scan", new Dictionary<string, object> { ["versionId"] = version });
            _modsVersion = version;
        }
        catch { }
        _modsLoading = false;
        RenderPage();
    }

    private async Task ToggleModAsync(InstalledMod mod, bool enabled)
    {
        try
        {
            await _rpc.CallAsync("mods_toggle", new Dictionary<string, object> { ["path"] = mod.Path, ["enabled"] = enabled });
            await LoadModsAsync();
        }
        catch { }
    }

    private async Task DeleteModAsync(string path)
    {
        try
        {
            await _rpc.CallAsync("mods_delete", new Dictionary<string, object> { ["path"] = path });
            await LoadModsAsync();
        }
        catch { }
    }

    private void RenderSaves()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("存档", 18, true));
        head.Children.Add(Text(_selectedVersion, 10, false, DimBrush));
        var refresh = new Button { Content = "刷新" };
        refresh.Click += async (_, _) => await LoadSavesAsync();
        head.Children.Add(refresh);
        PageHost.Children.Add(Card(head));

        var worlds = new StackPanel { Spacing = 4 };
        worlds.Children.Add(Text("世界", 12, true));
        if (_saves.Count == 0) worlds.Children.Add(Text("没有存档，或还没读取。", 10.5, false, DimBrush));
        foreach (var w in _saves)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            var info = new StackPanel { Spacing = 1 };
            info.Children.Add(Text(w.Name, 11, true));
            info.Children.Add(Text($"{w.PlayHours:F1} 小时 · {w.SizeBytes / 1024 / 1024} MB", 9, false, DimBrush));
            row.Children.Add(info);
            var b = new Button { Content = "备份", Tag = w.Id, IsEnabled = !_busy };
            b.Click += async (_, _) => await BackupWorldAsync(w);
            row.Children.Add(b);
            worlds.Children.Add(row);
        }
        PageHost.Children.Add(Card(worlds));

        var backups = new StackPanel { Spacing = 4 };
        backups.Children.Add(Text("备份", 12, true));
        if (_backups.Count == 0) backups.Children.Add(Text("还没有备份。", 10.5, false, DimBrush));
        foreach (var b in _backups)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            var info = new StackPanel { Spacing = 1 };
            info.Children.Add(Text(string.IsNullOrEmpty(b.Label) ? b.World : b.Label, 11, true));
            info.Children.Add(Text(DateTimeOffset.FromUnixTimeSeconds(b.Created).LocalDateTime.ToString("g"), 9, false, DimBrush));
            row.Children.Add(info);
            var rb = new Button { Content = "还原", Tag = b.Id, IsEnabled = !_busy };
            rb.Click += async (_, _) => await RestoreBackupAsync(b);
            row.Children.Add(rb);
            var db = new Button { Content = "删除", Tag = b.Id };
            db.Click += async (_, _) => await DeleteBackupAsync(b.Id);
            row.Children.Add(db);
            backups.Children.Add(row);
        }
        PageHost.Children.Add(Card(backups));
        if (_savesVersion != _selectedVersion) _ = LoadSavesAsync();
    }

    private async Task LoadSavesAsync()
    {
        if (_savesLoading) return;
        _savesLoading = true;
        try
        {
            _saves = await _rpc.CallAsync<List<WorldInfo>>("saves_list", new Dictionary<string, object> { ["versionId"] = _selectedVersion });
            _backups = await _rpc.CallAsync<List<BackupInfo>>("saves_list_backups", new Dictionary<string, object> { ["versionId"] = _selectedVersion });
            _savesVersion = _selectedVersion;
        }
        catch { }
        _savesLoading = false;
        RenderPage();
    }

    private async Task BackupWorldAsync(WorldInfo w)
    {
        _busy = true;
        try { await _rpc.CallAsync("saves_backup", new Dictionary<string, object> { ["versionId"] = _selectedVersion, ["saveId"] = w.Id, ["label"] = w.Name }, 300000); }
        catch (Exception ex) { _installLabel = "备份失败：" + ex.Message; }
        _busy = false;
        await LoadSavesAsync();
    }

    private async Task RestoreBackupAsync(BackupInfo b)
    {
        _busy = true;
        try { await _rpc.CallAsync("saves_restore", new Dictionary<string, object> { ["versionId"] = _selectedVersion, ["backupId"] = b.Id }, 300000); }
        catch (Exception ex) { _installLabel = "还原失败：" + ex.Message; }
        _busy = false;
        await LoadSavesAsync();
    }

    private async Task DeleteBackupAsync(string id)
    {
        try { await _rpc.CallAsync("saves_delete_backup", new Dictionary<string, object> { ["backupId"] = id }); await LoadSavesAsync(); }
        catch { }
    }

    private void RenderPacks()
    {
        var box = new StackPanel { Spacing = 6 };
        box.Children.Add(Text("整合包", 18, true));
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        var path = new TextBox { PlaceholderText = "粘贴 .mrpack 路径", Text = _packPath, Width = 320 };
        path.TextChanged += (_, _) => _packPath = path.Text;
        row.Children.Add(path);
        var inspect = new Button { Content = "检查" };
        inspect.Click += async (_, _) => await InspectPackAsync();
        row.Children.Add(inspect);
        var imp = new Button { Content = "导入", IsEnabled = _installTask == null };
        imp.Click += async (_, _) => await ImportPackAsync();
        row.Children.Add(imp);
        box.Children.Add(row);
        if (_packInfo != null)
            box.Children.Add(Text($"{_packInfo.Name} · MC {_packInfo.Dependencies.GetValueOrDefault("minecraft", "?")}", 10, false, DimBrush));
        var exp = new Button { Content = "导出当前版本", IsEnabled = !string.IsNullOrEmpty(_selectedVersion) };
        exp.Click += async (_, _) => await ExportPackAsync();
        box.Children.Add(exp);
        PageHost.Children.Add(Card(box));

        var list = new StackPanel { Spacing = 4 };
        list.Children.Add(Text("已导入", 12, true));
        if (_packs.Count == 0) list.Children.Add(Text("还没有导入整合包。", 10.5, false, DimBrush));
        foreach (var p in _packs)
            list.Children.Add(Text($"{p.Name} · {p.GameVersion} · {p.Loader} {p.LoaderVersion} · {p.ModCount} 个文件", 10, false, null));
        PageHost.Children.Add(Card(list));
        if (!_packsLoaded) _ = LoadPacksAsync();
    }

    private async Task InspectPackAsync()
    {
        try { _packInfo = await _rpc.CallAsync<PackIndex>("modpack_inspect", new Dictionary<string, object> { ["path"] = _packPath }, 60000); }
        catch (Exception ex) { _installLabel = "整合包检查失败：" + ex.Message; }
        RenderPage();
    }

    private async Task ImportPackAsync()
    {
        if (_installTask != null) return;
        _installProgress = 0; _installLabel = "准备导入整合包";
        try
        {
            var res = await _rpc.CallAsync("modpack_import_start", new Dictionary<string, object> { ["path"] = _packPath });
            if (res.TryGetProperty("taskId", out var tid)) _installTask = tid.GetString();
            RenderPage();
        }
        catch (Exception ex) { _installLabel = "整合包导入启动失败：" + ex.Message; RenderPage(); }
    }

    private async Task ExportPackAsync()
    {
        var dest = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads", _selectedVersion + ".mrpack");
        try { await _rpc.CallAsync("modpack_export", new Dictionary<string, object> { ["versionId"] = _selectedVersion, ["destination"] = dest, ["name"] = _selectedVersion, ["summary"] = "GlassMC 导出" }, 300000); }
        catch (Exception ex) { _installLabel = "整合包导出失败：" + ex.Message; RenderPage(); }
    }

    private async Task LoadPacksAsync()
    {
        try { _packs = await _rpc.CallAsync<List<PackRecord>>("modpack_list"); _packsLoaded = true; }
        catch { }
        RenderPage();
    }

    private void RenderOnline()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("联机", 18, true));
        head.Children.Add(Text(_tc?.Ready == true ? "已就绪" : (_tc?.Preparing == true ? "准备中" : "未启动"), 10, false, DimBrush));
        var refresh = new Button { Content = "刷新" };
        refresh.Click += async (_, _) => await RefreshOnlineAsync();
        head.Children.Add(refresh);
        PageHost.Children.Add(Card(head));

        var body = new StackPanel { Spacing = 6 };
        if (_tc != null)
        {
            body.Children.Add(Text($"Terracotta {_tc.Version}" + (_tc.Port != null ? $" · 端口 {_tc.Port}" : ""), 11, true));
            if (!string.IsNullOrEmpty(_tc.Error)) body.Children.Add(Text(_tc.Error, 10, false, new SolidColorBrush(Colors.IndianRed)));
            if (_tc.Preparing) body.Children.Add(Text(_tc.PrepareText, 10, false, DimBrush));
        }
        var actions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        var start = new Button { Content = "启动/刷新隧道" };
        start.Click += async (_, _) => await RefreshOnlineAsync();
        actions.Children.Add(start);
        var create = new Button { Content = "创建房间", IsEnabled = _tc?.Ready == true };
        create.Click += async (_, _) => await CreateRoomAsync();
        actions.Children.Add(create);
        var leave = new Button { Content = "退出" };
        leave.Click += async (_, _) => await LeaveRoomAsync();
        actions.Children.Add(leave);
        body.Children.Add(actions);
        var jrow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        var room = new TextBox { PlaceholderText = "房间码", Text = _tcRoom, Width = 160 };
        room.TextChanged += (_, _) => _tcRoom = room.Text;
        jrow.Children.Add(room);
        var join = new Button { Content = "加入房间", IsEnabled = _tc?.Ready == true };
        join.Click += async (_, _) => await JoinRoomAsync();
        jrow.Children.Add(join);
        body.Children.Add(jrow);
        PageHost.Children.Add(Card(body));
        if (!_onlineLoaded) _ = LoadOnlineAsync();
    }

    private void RenderServers()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("服务器", 18, true));
        var ping = new Button { Content = "全部 Ping" };
        ping.Click += async (_, _) => await PingServersAsync();
        head.Children.Add(ping);
        PageHost.Children.Add(Card(head));

        var list = new StackPanel { Spacing = 4 };
        if (_servers.Count == 0) list.Children.Add(Text("还没有收藏服务器。", 10.5, false, DimBrush));
        foreach (var srv in _servers)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            var info = new StackPanel { Spacing = 1 };
            info.Children.Add(Text(string.IsNullOrEmpty(srv.Name) ? srv.Address : srv.Name, 11, true));
            info.Children.Add(Text($"{srv.Address}:{srv.Port}" + (srv.LastPingMs != null ? $" · {srv.LastPingMs} ms" : "") + (srv.PlayersOnline != null ? $" · {srv.PlayersOnline} 人" : ""), 9, false, DimBrush));
            row.Children.Add(info);
            var del = new Button { Content = "删除", Tag = srv.Id };
            del.Click += async (_, _) => await RemoveServerAsync(srv.Id);
            row.Children.Add(del);
            list.Children.Add(row);
        }
        PageHost.Children.Add(Card(list));
        if (!_serversLoaded) _ = LoadServersAsync();
    }

    private void RenderDiagnostics()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("诊断", 18, true));
        var scan = new Button { Content = "重新扫描" };
        scan.Click += async (_, _) => await LoadDiagnosticsAsync();
        head.Children.Add(scan);
        var export = new Button { Content = "导出日志" };
        export.Click += async (_, _) => await ExportLogsAsync();
        head.Children.Add(export);
        PageHost.Children.Add(Card(head));

        if (_crash != null && !string.IsNullOrEmpty(_crash.Title))
        {
            var box = new StackPanel { Spacing = 3 };
            box.Children.Add(Text(_crash.Title, 12, true));
            box.Children.Add(Text(_crash.Reason, 10, false, DimBrush));
            foreach (var s in _crash.Suggestions) box.Children.Add(Text("· " + s, 10, false, DimBrush));
            if (!string.IsNullOrEmpty(_crash.Excerpt)) box.Children.Add(Text(_crash.Excerpt, 9, false, DimBrush));
            PageHost.Children.Add(Card(box));
        }

        var cleanup = new StackPanel { Spacing = 3 };
        cleanup.Children.Add(Text("可清理项", 12, true));
        if (_cleanup.Count == 0) cleanup.Children.Add(Text("没有可清理项。", 10, false, DimBrush));
        foreach (var item in _cleanup) cleanup.Children.Add(Text($"{item.Description} · {item.Size / 1024 / 1024} MB", 10, false, DimBrush));
        PageHost.Children.Add(Card(cleanup));
        if (!_diagLoaded) _ = LoadDiagnosticsAsync();
    }

    private async Task LoadOnlineAsync()
    {
        try { _tc = await _rpc.CallAsync<TcSnapshot>("tc_snapshot"); _onlineLoaded = true; }
        catch { }
        RenderPage();
    }

    private async Task RefreshOnlineAsync()
    {
        try { await _rpc.CallAsync("tc_refresh", null, 300000); } catch (Exception ex) { _installLabel = "联机准备失败：" + ex.Message; }
        await LoadOnlineAsync();
    }

    private async Task CreateRoomAsync()
    {
        try { await _rpc.CallAsync("tc_create_room", new Dictionary<string, object> { ["player"] = _boot?.ActiveAccount?.Username ?? "Player" }); }
        catch (Exception ex) { _installLabel = "创建房间失败：" + ex.Message; }
        await LoadOnlineAsync();
    }

    private async Task JoinRoomAsync()
    {
        try { await _rpc.CallAsync("tc_join_room", new Dictionary<string, object> { ["room"] = _tcRoom, ["player"] = _boot?.ActiveAccount?.Username ?? "Player" }); }
        catch (Exception ex) { _installLabel = "加入房间失败：" + ex.Message; }
        await LoadOnlineAsync();
    }

    private async Task LeaveRoomAsync()
    {
        try { await _rpc.CallAsync("tc_leave"); } catch { }
        await LoadOnlineAsync();
    }

    private async Task LoadServersAsync()
    {
        try { _servers = await _rpc.CallAsync<List<ServerEntry>>("servers_list"); _serversLoaded = true; }
        catch { }
        RenderPage();
    }

    private async Task PingServersAsync()
    {
        try { _servers = await _rpc.CallAsync<List<ServerEntry>>("servers_ping_all", null, 60000); _serversLoaded = true; }
        catch { }
        RenderPage();
    }

    private async Task RemoveServerAsync(string id)
    {
        try { await _rpc.CallAsync("servers_remove", new Dictionary<string, object> { ["id"] = id }); } catch { }
        _serversLoaded = false;
        await LoadServersAsync();
    }

    private async Task LoadDiagnosticsAsync()
    {
        try
        {
            _crash = await _rpc.CallAsync<CrashExplain>("diagnostics_crash", new Dictionary<string, object> { ["versionId"] = _selectedVersion });
            _cleanup = await _rpc.CallAsync<List<CleanupItem>>("diagnostics_cleanup_scan", new Dictionary<string, object> { ["versionId"] = _selectedVersion });
            _diagLoaded = true;
        }
        catch { }
        RenderPage();
    }

    private async Task ExportLogsAsync()
    {
        try
        {
            var res = await _rpc.CallAsync("diagnostics_logs_export", new Dictionary<string, object> { ["versionId"] = _selectedVersion }, 120000);
            if (res.TryGetProperty("path", out var p)) _installLabel = "日志已导出：" + p.GetString();
            RenderPage();
        }
        catch (Exception ex) { _installLabel = "日志导出失败：" + ex.Message; RenderPage(); }
    }

    private void RenderFrp()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("FRP 穿透", 18, true));
        head.Children.Add(Text(_frp?.Running == true ? "运行中" : "未运行", 10, false, DimBrush));
        var save = new Button { Content = "保存" };
        save.Click += async (_, _) => await SaveFrpAsync();
        head.Children.Add(save);
        var start = new Button { Content = "启动" };
        start.Click += async (_, _) => await FrpActionAsync("frp_start");
        head.Children.Add(start);
        var stop = new Button { Content = "停止" };
        stop.Click += async (_, _) => await FrpActionAsync("frp_stop");
        head.Children.Add(stop);
        PageHost.Children.Add(Card(head));

        var box = new StackPanel { Spacing = 4 };
        var addr = new TextBox { PlaceholderText = "服务器地址", Text = _frpCfg.ServerAddr, Width = 300 };
        addr.TextChanged += (_, _) => _frpCfg.ServerAddr = addr.Text;
        box.Children.Add(addr);
        var token = new TextBox { PlaceholderText = "Token", Text = _frpCfg.Token, Width = 300 };
        token.TextChanged += (_, _) => _frpCfg.Token = token.Text;
        box.Children.Add(token);
        PageHost.Children.Add(Card(box));
        if (!_extrasLoaded) _ = LoadExtrasAsync();
    }

    private void RenderTune()
    {
        var box = new StackPanel { Spacing = 6 };
        box.Children.Add(Text("调优", 18, true));
        if (_mem != null) box.Children.Add(Text($"推荐内存 {_mem.RecommendedGb} GB · {_mem.Reason}", 10, false, DimBrush));
        var low = new CheckBox { Content = "低内存模式", IsChecked = _tweaks?.LowMemory == true };
        low.Click += async (_, _) => await SetTweakAsync("lowMemory", low.IsChecked == true);
        box.Children.Add(low);
        var gc = new CheckBox { Content = "智能 GC", IsChecked = _tweaks?.SmartGc == true };
        gc.Click += async (_, _) => await SetTweakAsync("smartGc", gc.IsChecked == true);
        box.Children.Add(gc);
        var touch = new CheckBox { Content = "触控模式", IsChecked = _tweaks?.TouchMode == true };
        touch.Click += async (_, _) => await SetTweakAsync("touchMode", touch.IsChecked == true);
        box.Children.Add(touch);
        PageHost.Children.Add(Card(box));
        if (!_extrasLoaded) _ = LoadExtrasAsync();
    }

    private void RenderCommunity()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("社区分享", 18, true));
        var copy = new Button { Content = "复制分享文案" };
        copy.Click += (_, _) => CopyText(_share);
        head.Children.Add(copy);
        PageHost.Children.Add(Card(head));
        var text = new TextBlock { Text = string.IsNullOrEmpty(_share) ? "选择版本后生成分享文案。" : _share, TextWrapping = TextWrapping.Wrap, FontFamily = new FontFamily("Consolas") };
        PageHost.Children.Add(Card(text));
        if (!_extrasLoaded) _ = LoadExtrasAsync();
    }

    private void RenderUpdate()
    {
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        head.Children.Add(Text("更新", 18, true));
        var check = new Button { Content = "检查更新" };
        check.Click += async (_, _) => await CheckUpdateAsync();
        head.Children.Add(check);
        PageHost.Children.Add(Card(head));
        var box = new StackPanel { Spacing = 3 };
        if (_update != null)
        {
            box.Children.Add(Text($"当前 {_update.Current} → 最新 {_update.Latest}", 11, true));
            box.Children.Add(Text(_update.HasUpdate ? $"发现新版本 {_update.AssetName}" : "已是最新版本", 10, false, DimBrush));
            if (!string.IsNullOrEmpty(_update.Notes)) box.Children.Add(Text(_update.Notes, 9.5, false, DimBrush));
        }
        else box.Children.Add(Text("尚未检查。", 10, false, DimBrush));
        PageHost.Children.Add(Card(box));
        if (!_extrasLoaded) _ = LoadExtrasAsync();
    }

    private void RenderTasks()
    {
        PageHost.Children.Add(Card(Text("任务", 18, true)));
        var list = new StackPanel { Spacing = 4 };
        if (_tasks.Count == 0) list.Children.Add(Text("没有任务记录。", 10, false, DimBrush));
        foreach (var t in _tasks)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            row.Children.Add(Text(string.IsNullOrEmpty(t.Label) ? t.Method : t.Label, 10, true));
            row.Children.Add(Text($"{t.Status} · {(int)(t.Frac * 100)}%", 9, false, DimBrush));
            if (t.Status == "running")
            {
                var cancel = new Button { Content = "取消", Tag = t.TaskId };
                cancel.Click += async (_, _) => await CancelTaskAsync(t.TaskId);
                row.Children.Add(cancel);
            }
            list.Children.Add(row);
        }
        PageHost.Children.Add(Card(list));
        if (!_extrasLoaded) _ = LoadExtrasAsync();
    }

    private void RenderAbout()
    {
        var box = new StackPanel { Spacing = 4 };
        box.Children.Add(Text("GlassMC", 22, true));
        box.Children.Add(Text("版本 1.5.0", 10, false, DimBrush));
        box.Children.Add(Text("macOS 原生液态玻璃 Minecraft 启动器", 10, false, DimBrush));
        box.Children.Add(Text("共享 Rust 核心 · SwiftUI / AppKit / WinUI 3 / GTK4", 9, false, DimBrush));
        PageHost.Children.Add(Card(box));
    }

    private async Task LoadExtrasAsync()
    {
        if (_extrasLoaded) return;
        _extrasLoaded = true;
        try
        {
            _frp = await _rpc.CallAsync<FrpStatus>("frp_status");
            _frpCfg = await _rpc.CallAsync<FrpConfig>("frp_config_get");
            _tweaks = await _rpc.CallAsync<TweakPrefs>("tweaks_get");
            _mem = await _rpc.CallAsync<MemRecommend>("memory_recommend", new Dictionary<string, object> { ["versionId"] = _selectedVersion });
            var share = await _rpc.CallAsync("community_share_text", new Dictionary<string, object> { ["versionId"] = _selectedVersion });
            if (share.TryGetProperty("text", out var st)) _share = st.GetString() ?? "";
            _update = await _rpc.CallAsync<UpdateInfo>("update_check", null, 60000);
            _tasks = await _rpc.CallAsync<List<TaskInfo>>("tasks_list");
        }
        catch { }
        RenderPage();
    }

    private async Task SaveFrpAsync()
    {
        try
        {
            await _rpc.CallAsync("frp_config_save", new Dictionary<string, object> { ["config"] = new Dictionary<string, object>
            {
                ["serverAddr"] = _frpCfg.ServerAddr, ["serverPort"] = _frpCfg.ServerPort, ["token"] = _frpCfg.Token,
                ["remotePort"] = _frpCfg.RemotePort, ["localPort"] = _frpCfg.LocalPort, ["protocol"] = _frpCfg.Protocol
            }});
        }
        catch { }
    }

    private async Task FrpActionAsync(string method)
    {
        try { await _rpc.CallAsync(method); } catch { }
        _frp = await _rpc.CallAsync<FrpStatus>("frp_status");
        RenderPage();
    }

    private async Task SetTweakAsync(string key, bool value)
    {
        try
        {
            var patch = new Dictionary<string, object> { [key] = value };
            _tweaks = await _rpc.CallAsync<TweakPrefs>("tweaks_set", new Dictionary<string, object> { ["patch"] = patch });
        }
        catch { }
        RenderPage();
    }

    private async Task CancelTaskAsync(string id)
    {
        try { await _rpc.CallAsync("tasks_cancel", new Dictionary<string, object> { ["taskId"] = id }); } catch { }
        _tasks = await _rpc.CallAsync<List<TaskInfo>>("tasks_list");
        RenderPage();
    }

    private async Task CheckUpdateAsync()
    {
        try { _update = await _rpc.CallAsync<UpdateInfo>("update_check", null, 60000); } catch { }
        RenderPage();
    }

    private void CopyText(string text)
    {
        var dp = new Windows.ApplicationModel.DataTransfer.DataPackage();
        dp.SetText(text);
        Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(dp);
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
        PageHost.Children.Add(Card(Text("颜色、透明度、布局与完整 JSON。保存后写入共享 theme.json；原生端不使用 CSS/元素选择器。", 11, false, DimBrush)));

        var presets = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        foreach (var p in ThemePresets.All)
        {
            var b = new Button { Content = p.Name, Tag = p.Id };
            b.Click += (_, _) =>
            {
                _activeTheme = ThemeFromPreset(p);
                _ = SaveThemeAsync();
                ApplyPreview();
                RenderPage();
            };
            presets.Children.Add(b);
        }
        PageHost.Children.Add(Card(presets));

        PageHost.Children.Add(ColorCard("颜色", new (string, Func<string?>)[]
        {
            ("主强调色", () => _activeTheme.Colors?.Accent),
            ("次强调色", () => _activeTheme.Colors?.Accent2),
            ("窗口底色", () => _activeTheme.Colors?.Shell),
            ("侧栏底色", () => _activeTheme.Colors?.Sidebar),
            ("主文字", () => _activeTheme.Colors?.Text),
            ("次文字", () => _activeTheme.Colors?.TextDim),
            ("描边", () => _activeTheme.Colors?.Border)
        }));

        var sliders = new StackPanel { Spacing = 6 };
        sliders.Children.Add(Text("透明度与尺寸", 12, true));
        sliders.Children.Add(SliderRow("窗口不透明度", 0, 1, _activeTheme.Alpha?.Shell ?? .84, v => { _activeTheme.Alpha ??= new ThemeAlpha(); _activeTheme.Alpha.Shell = v; }));
        sliders.Children.Add(SliderRow("侧栏不透明度", 0, 1, _activeTheme.Alpha?.Sidebar ?? .52, v => { _activeTheme.Alpha ??= new ThemeAlpha(); _activeTheme.Alpha.Sidebar = v; }));
        sliders.Children.Add(SliderRow("卡片不透明度", 0, .5, _activeTheme.Alpha?.Card ?? .062, v => { _activeTheme.Alpha ??= new ThemeAlpha(); _activeTheme.Alpha.Card = v; }));
        sliders.Children.Add(SliderRow("玻璃系数", 0, 1, _activeTheme.Alpha?.Glass ?? 1, v => { _activeTheme.Alpha ??= new ThemeAlpha(); _activeTheme.Alpha.Glass = v; }));
        sliders.Children.Add(SliderRow("侧栏宽度", 56, 360, _activeTheme.Layout?.SidebarWidth ?? 208, v => { _activeTheme.Layout ??= new ThemeLayout(); _activeTheme.Layout.SidebarWidth = v; }));
        sliders.Children.Add(SliderRow("大圆角", 0, 40, _activeTheme.Radius?.Lg ?? 14, v => { _activeTheme.Radius ??= new ThemeRadius(); _activeTheme.Radius.Lg = v; }));
        PageHost.Children.Add(Card(sliders));

        var json = new StackPanel { Spacing = 6 };
        var jh = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        jh.Children.Add(Text("完整 JSON", 12, true));
        var export = new Button { Content = "导出" };
        var import = new Button { Content = "导入" };
        var jsonBox = new TextBox { AcceptsReturn = true, TextWrapping = TextWrapping.NoWrap, FontFamily = new FontFamily("Consolas"), Height = 180, PlaceholderText = "主题 JSON" };
        export.Click += (_, _) => jsonBox.Text = JsonSerializer.Serialize(_activeTheme, new JsonSerializerOptions { WriteIndented = true });
        import.Click += (_, _) =>
        {
            try
            {
                var t = JsonSerializer.Deserialize<ThemeInfo>(jsonBox.Text ?? "", new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
                if (t != null) { _activeTheme = t; _ = SaveThemeAsync(); ApplyPreview(); RenderPage(); }
            }
            catch { }
        };
        jh.Children.Add(export); jh.Children.Add(import);
        json.Children.Add(jh); json.Children.Add(jsonBox);
        PageHost.Children.Add(Card(json));

        var actions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var save = new Button { Content = "保存主题" };
        save.Click += async (_, _) => await SaveThemeAsync();
        var reset = new Button { Content = "恢复默认" };
        reset.Click += async (_, _) => { _activeTheme = ThemeInfo.Default(); ApplyPreview(); await SaveThemeAsync(); RenderPage(); };
        actions.Children.Add(save); actions.Children.Add(reset);
        PageHost.Children.Add(actions);
    }

    private Border ColorCard(string title, (string Label, Func<string?> Get)[] items)
    {
        var grid = new Grid { ColumnSpacing = 8, RowSpacing = 5 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(150) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(30) });
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var head = Text(title, 12, true);
        grid.Children.Add(head);
        Grid.SetColumnSpan(head, 3);
        int row = 1;
        foreach (var item in items)
        {
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var label = Text(item.Label, 10.5, false, DimBrush);
            grid.Children.Add(label); Grid.SetRow(label, row); Grid.SetColumn(label, 0);
            var box = new TextBox { Text = item.Get() ?? "#FFFFFF", FontFamily = new FontFamily("Consolas"), FontSize = 10 };
            var preview = new Border { Width = 18, Height = 18, CornerRadius = new CornerRadius(4), Background = new SolidColorBrush(ParseColor(item.Get() ?? "#FFFFFF")), VerticalAlignment = VerticalAlignment.Center };
            box.LostFocus += (_, _) =>
            {
                var hex = box.Text?.Trim() ?? "";
                if (!hex.StartsWith("#")) hex = "#" + hex;
                if (hex.Length == 7) { preview.Background = new SolidColorBrush(ParseColor(hex)); ApplyThemeColor(label: item.Label, hex: hex); ApplyPreview(); }
            };
            grid.Children.Add(box); Grid.SetRow(box, row); Grid.SetColumn(box, 1);
            grid.Children.Add(preview); Grid.SetRow(preview, row); Grid.SetColumn(preview, 2);
            row++;
        }
        return Card(grid);
    }

    private void ApplyThemeColor(string label, string hex)
    {
        _activeTheme.Colors ??= new ThemeColors();
        switch (label)
        {
            case "主强调色": _activeTheme.Colors.Accent = hex; break;
            case "次强调色": _activeTheme.Colors.Accent2 = hex; break;
            case "窗口底色": _activeTheme.Colors.Shell = hex; break;
            case "侧栏底色": _activeTheme.Colors.Sidebar = hex; break;
            case "主文字": _activeTheme.Colors.Text = hex; break;
            case "次文字": _activeTheme.Colors.TextDim = hex; break;
            case "描边": _activeTheme.Colors.Border = hex; break;
        }
    }

    private UIElement SliderRow(string label, double min, double max, double value, Action<double> set)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        row.Children.Add(Text(label, 10.5, false, DimBrush));
        var s = new Slider { Minimum = min, Maximum = max, Value = value, Width = 260, StepFrequency = max > 10 ? 1 : 0.01 };
        s.ValueChanged += (_, e) => { set(e.NewValue); ApplyPreview(); };
        row.Children.Add(s);
        return row;
    }

    private async Task SaveThemeAsync()
    {
        try { await _rpc.CallAsync("theme_save", new Dictionary<string, object> { ["theme"] = _activeTheme }); }
        catch { }
    }

    private static ThemeInfo ThemeFromPreset(ThemePreset p)
    {
        var t = ThemeInfo.Default();
        t.Id = p.Id; t.Name = p.Name; t.Mode = p.Mode;
        t.Colors ??= new ThemeColors();
        t.Colors.Accent = p.Accent; t.Colors.Accent2 = p.Accent2; t.Colors.AccentHi = p.Accent;
        t.Colors.Shell = p.Shell; t.Colors.Sidebar = p.Sidebar; t.Colors.Text = p.Text;
        t.Colors.TextDim = p.Text; t.Colors.TextDimmer = p.Text; t.Colors.Border = p.Accent;
        if (p.Mode == "light")
        {
            t.Alpha ??= new ThemeAlpha();
            t.Alpha.Shell = .88; t.Alpha.Sidebar = .55; t.Alpha.Card = .70;
            t.Alpha.Border = .14; t.Alpha.BorderHi = .28;
        }
        if (p.Id == "contrast")
        {
            t.Radius ??= new ThemeRadius();
            t.Radius.Xl = 4; t.Radius.Lg = 3; t.Radius.Md = 2; t.Radius.Sm = 2; t.Radius.Shell = 0;
        }
        return t;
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
