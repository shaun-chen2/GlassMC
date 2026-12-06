import SwiftUI

// MARK: - 基础组件

struct GlassCard<Content: View>: View {
    @ObservedObject var app: AppState
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(app.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(app.border, lineWidth: 1)
                    )
            )
    }
}

struct StatTile: View {
    @ObservedObject var app: AppState
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value)
                .font(.system(size: 23, weight: .semibold, design: .rounded))
                .foregroundStyle(app.textColor)
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(app.dimText)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(app.card))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(app.border, lineWidth: 1))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color.opacity(configuration.isPressed ? 0.78 : 1)))
    }
}

// MARK: - 根视图

struct RootView: View {
    @ObservedObject var app: AppState

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(app.border).frame(width: 1)
            content
        }
        .background(app.shell)
        .preferredColorScheme(app.isLight ? .light : .dark)
        .frame(minWidth: 960, minHeight: 640)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [app.accent, app.accent2], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 28, height: 28)
                    .overlay(Image(systemName: "cube.transparent").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 1) {
                    Text("GlassMC").font(.system(size: 14, weight: .semibold)).foregroundStyle(app.textColor)
                    Text("Native · SwiftUI").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 14)

            Text("导航").font(.system(size: 9.5, weight: .medium, design: .monospaced)).foregroundStyle(app.dimText.opacity(0.7))
                .padding(.horizontal, 10)
                .padding(.bottom, 3)

            ForEach(NavPage.allCases, id: \.self) { item in
                Button {
                    app.page = item
                    if item == .home { app.refreshLog() }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.icon).font(.system(size: 13, weight: .medium)).frame(width: 17)
                        Text(item.title).font(.system(size: 12.5, weight: app.page == item ? .semibold : .regular))
                        Spacer()
                        if item == .versions, let n = app.boot?.installed.count {
                            Text("\(n)").font(.system(size: 10, design: .monospaced)).foregroundStyle(app.dimText)
                        }
                    }
                    .foregroundStyle(app.page == item ? app.textColor : app.dimText)
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(app.page == item ? app.accent.opacity(0.16) : Color.clear))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            if let account = app.boot?.activeAccount {
                HStack(spacing: 9) {
                    Circle()
                        .fill(LinearGradient(colors: [app.accent, app.accent2], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 30, height: 30)
                        .overlay(Text(String(account.username.prefix(1)).uppercased()).font(.system(size: 12, weight: .bold)).foregroundStyle(.white))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(account.username).font(.system(size: 12, weight: .medium)).foregroundStyle(app.textColor).lineLimit(1)
                        Text(account.type == "offline" ? "离线账号" : account.type).font(.system(size: 9.5)).foregroundStyle(app.dimText)
                    }
                    Spacer()
                }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(app.card))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(app.border, lineWidth: 1))
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 10)
        .frame(width: app.sidebarWidth)
        .background(app.sidebar)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.page.title).font(.system(size: 21, weight: .semibold)).foregroundStyle(app.textColor)
                    Text(app.status).font(.system(size: 11)).foregroundStyle(app.dimText)
                }
                Spacer()
                if app.busy { ProgressView().controlSize(.small).tint(app.accent) }
                Button(app.running ? "结束游戏" : "刷新") {
                    if app.running { app.killGame() } else { app.refresh() }
                }
                .buttonStyle(.borderless)
                .font(.system(size: 12))
                .foregroundStyle(app.running ? Color.red : app.dimText)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch app.page {
                    case .home: HomeView(app: app)
                    case .versions: VersionsView(app: app)
                    case .install: InstallView(app: app)
                    case .mods: ModsView(app: app)
                    case .saves: SavesView(app: app)
                    case .packs: PacksView(app: app)
                    case .online: OnlineView(app: app)
                    case .servers: ServersView(app: app)
                    case .diagnostics: DiagnosticsView(app: app)
                    case .frp: FrpView(app: app)
                    case .tune: TuneView(app: app)
                    case .community: CommunityView(app: app)
                    case .update: UpdateView(app: app)
                    case .tasks: TasksView(app: app)
                    case .about: AboutView(app: app)
                    case .accounts: AccountsView(app: app)
                    case .settings: SettingsView(app: app)
                    case .theme: ThemeView(app: app)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
        .background(app.shell.opacity(0.55))
    }
}

// MARK: - 首页

struct HomeView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 8) {
                Text("READY TO LAUNCH").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(app.accent.opacity(0.85))
                Text(app.selectedVersion.isEmpty ? "选一个版本开始" : app.selectedVersion)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(app.textColor)
                if let v = app.boot?.installed.first(where: { $0.id == app.selectedVersion }) {
                    Text("\(LoaderName.display(v.loader)) · \(v.mods) 个模组 · \(v.missingLibs == 0 ? "依赖完整" : "缺 \(v.missingLibs) 个库")")
                        .font(.system(size: 11.5)).foregroundStyle(app.dimText)
                }
                HStack(spacing: 10) {
                    Button(app.busy ? "处理中…" : "启动游戏") { app.launch() }
                        .buttonStyle(PrimaryButtonStyle(color: app.accent))
                        .disabled(app.busy || app.selectedVersion.isEmpty)
                    Button("刷新日志") { app.refreshLog() }
                        .buttonStyle(.borderless).font(.system(size: 12)).foregroundStyle(app.dimText)
                }
                .padding(.top, 6)
            }
        }

        HStack(spacing: 12) {
            StatTile(app: app, value: "\(app.boot?.installed.count ?? 0)", label: "已装版本")
            StatTile(app: app, value: "\((app.boot?.installed.reduce(0) { $0 + $1.mods }) ?? 0)", label: "模组总数")
            StatTile(app: app, value: "\(app.boot?.java.count ?? 0)", label: "可用 Java")
            StatTile(app: app, value: "\(Int(app.memoryGB)) GB", label: "分配内存")
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("启动日志").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                    Spacer()
                    Text("game-latest.log").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                }
                ScrollView {
                    Text(app.logText.isEmpty ? "还没有启动日志。" : app.logText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(app.logText.isEmpty ? app.dimText : app.textColor.opacity(0.82))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 170)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: "#121212").opacity(app.isLight ? 0.05 : 0.28)))
            }
        }
    }
}

// MARK: - 版本

struct VersionsView: View {
    @ObservedObject var app: AppState

    var body: some View {
        if let versions = app.boot?.installed, !versions.isEmpty {
            ForEach(versions) { v in
                Button { app.select(v.id) } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(v.id == app.selectedVersion ? app.accent.opacity(0.22) : app.card)
                            .frame(width: 34, height: 34)
                            .overlay(Image(systemName: "cube.fill").font(.system(size: 14)).foregroundStyle(v.id == app.selectedVersion ? app.accent : app.dimText))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(v.id).font(.system(size: 13, weight: .medium)).foregroundStyle(app.textColor)
                            Text("\(LoaderName.display(v.loader)) · \(v.mods) 模组 · \(v.isolated ? "隔离实例" : "共享目录")")
                                .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                        }
                        Spacer()
                        if !v.jarOk { Text("缺主 jar").font(.system(size: 10)).foregroundStyle(.red) }
                        if v.missingLibs > 0 { Text("缺 \(v.missingLibs) 库").font(.system(size: 10)).foregroundStyle(.orange) }
                        if v.id == app.selectedVersion {
                            Text("已选择").font(.system(size: 10, weight: .medium)).foregroundStyle(app.accent)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(app.card))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(v.id == app.selectedVersion ? app.accent.opacity(0.5) : app.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        } else {
            GlassCard(app: app) {
                Text("还没有安装任何版本。安装功能会在下一批迁移到原生 UI。")
                    .font(.system(size: 12)).foregroundStyle(app.dimText)
            }
        }
    }
}

// MARK: - 账号

struct AccountsView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 10) {
                Text("添加离线账号").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                HStack {
                    TextField("玩家名", text: $app.offlineName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                    Button("添加") { app.addOffline() }
                        .buttonStyle(PrimaryButtonStyle(color: app.accent))
                }
            }
        }
        ForEach(app.boot?.accounts ?? []) { account in
            HStack(spacing: 11) {
                Circle().fill(app.accent.opacity(0.2)).frame(width: 30, height: 30)
                    .overlay(Text(String(account.username.prefix(1)).uppercased()).font(.system(size: 12, weight: .bold)).foregroundStyle(app.accent))
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.username).font(.system(size: 13, weight: .medium)).foregroundStyle(app.textColor)
                    Text(account.type == "offline" ? "离线" : account.type).font(.system(size: 10.5)).foregroundStyle(app.dimText)
                }
                Spacer()
                if app.boot?.activeAccount?.id == account.id {
                    Text("当前").font(.system(size: 10, weight: .medium)).foregroundStyle(app.accent)
                } else {
                    Button("切换") { app.setActive(account) }
                        .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.dimText)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(app.card))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(app.border, lineWidth: 1))
        }
    }
}

// MARK: - 设置

struct SettingsView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 10) {
                Text("运行环境").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                LabeledContent("平台") { Text("\(app.boot?.platform ?? "—") · \(app.boot?.arch ?? "")") }
                LabeledContent("数据目录") { Text(app.boot?.dataRoot ?? "—").font(.system(size: 10.5, design: .monospaced)).lineLimit(1) }
                LabeledContent("游戏目录") { Text(app.boot?.gameDir ?? "—").font(.system(size: 10.5, design: .monospaced)).lineLimit(1) }
            }
            .font(.system(size: 12))
            .foregroundStyle(app.textColor)
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("内存").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                    Spacer()
                    Text("\(Int(app.memoryGB)) GB").font(.system(size: 12, design: .monospaced)).foregroundStyle(app.accent)
                }
                Slider(value: $app.memoryGB, in: 1...32, step: 1) { editing in
                    if !editing { app.saveMemory() }
                }
                Text("建议：大型整合包给 8–12 GB；不要超过系统内存的一半。")
                    .font(.system(size: 10.5)).foregroundStyle(app.dimText)
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Java 运行时").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                if let list = app.boot?.java, !list.isEmpty {
                    ForEach(list) { j in
                        HStack {
                            Text("Java \(j.version)").font(.system(size: 11.5, weight: .medium)).foregroundStyle(app.textColor)
                            Text(j.vendor).font(.system(size: 10.5)).foregroundStyle(app.dimText)
                            Spacer()
                            Text(j.arch).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                        }
                    }
                } else {
                    Text("未检测到 Java").font(.system(size: 11)).foregroundStyle(app.dimText)
                }
            }
        }
    }
}

// MARK: - 外观

import SwiftUI

final class ThemeDraft: ObservableObject {
    @Published var theme: Theme
    var onChange: ((Theme) -> Void)?

    init(theme: Theme, onChange: ((Theme) -> Void)? = nil) {
        self.theme = theme
        self.onChange = onChange
    }

    private func changed() {
        let t = theme
        theme = t
        onChange?(t)
    }

    func setTheme(_ t: Theme) {
        theme = t
        onChange?(t)
    }

    func setColor(_ key: String, _ value: String) {
        if theme.colors == nil { theme.colors = ThemeColors() }
        switch key {
        case "accent": theme.colors?.accent = value
        case "accent2": theme.colors?.accent2 = value
        case "accentHi": theme.colors?.accentHi = value
        case "shell": theme.colors?.shell = value
        case "sidebar": theme.colors?.sidebar = value
        case "card": theme.colors?.card = value
        case "text": theme.colors?.text = value
        case "textDim": theme.colors?.textDim = value
        case "textDimmer": theme.colors?.textDimmer = value
        case "border": theme.colors?.border = value
        default: break
        }
        changed()
    }

    func setAlpha(_ key: String, _ value: Double) {
        if theme.alpha == nil { theme.alpha = ThemeAlpha() }
        switch key {
        case "shell": theme.alpha?.shell = value
        case "sidebar": theme.alpha?.sidebar = value
        case "card": theme.alpha?.card = value
        case "glass": theme.alpha?.glass = value
        default: break
        }
        changed()
    }

    func setRadius(_ key: String, _ value: Double) {
        if theme.radius == nil { theme.radius = ThemeRadius() }
        switch key {
        case "xl": theme.radius?.xl = value
        case "lg": theme.radius?.lg = value
        case "md": theme.radius?.md = value
        case "sm": theme.radius?.sm = value
        case "shell": theme.radius?.shell = value
        default: break
        }
        changed()
    }

    func setLayout(_ key: String, _ value: Double) {
        if theme.layout == nil { theme.layout = ThemeLayout() }
        switch key {
        case "sidebarWidth": theme.layout?.sidebarWidth = value
        case "titlebarHeight": theme.layout?.titlebarHeight = value
        case "pagePad": theme.layout?.pagePad = value
        case "cardPad": theme.layout?.cardPad = value
        case "navHeight": theme.layout?.navHeight = value
        case "density": theme.layout?.density = value
        default: break
        }
        changed()
    }

    func setMode(_ mode: String) {
        theme.mode = mode
        changed()
    }

    func colorBinding(_ key: String) -> Binding<Color> {
        Binding(
            get: { Color(hex: self.colorHex(key)) },
            set: { self.setColor(key, $0.hexString) }
        )
    }

    func colorHex(_ key: String) -> String {
        switch key {
        case "accent": return theme.colors?.accent ?? "#5F9FD6"
        case "accent2": return theme.colors?.accent2 ?? "#8B7FE8"
        case "accentHi": return theme.colors?.accentHi ?? "#93C7F0"
        case "shell": return theme.colors?.shell ?? "#080E18"
        case "sidebar": return theme.colors?.sidebar ?? "#040910"
        case "card": return theme.colors?.card ?? "#FFFFFF"
        case "text": return theme.colors?.text ?? "#EDF4FD"
        case "textDim": return theme.colors?.textDim ?? "#A9BCD2"
        case "textDimmer": return theme.colors?.textDimmer ?? "#7E92A9"
        case "border": return theme.colors?.border ?? "#88B4DC"
        default: return "#FFFFFF"
        }
    }

    func alphaBinding(_ key: String) -> Binding<Double> {
        Binding(
            get: {
                switch key {
                case "shell": return self.theme.alpha?.shell ?? 0.84
                case "sidebar": return self.theme.alpha?.sidebar ?? 0.52
                case "card": return self.theme.alpha?.card ?? 0.062
                default: return self.theme.alpha?.glass ?? 1
                }
            },
            set: { self.setAlpha(key, $0) }
        )
    }

    func layoutBinding(_ key: String) -> Binding<Double> {
        Binding(
            get: {
                switch key {
                case "sidebarWidth": return self.theme.layout?.sidebarWidth ?? 208
                case "titlebarHeight": return self.theme.layout?.titlebarHeight ?? 44
                case "pagePad": return self.theme.layout?.pagePad ?? 18
                case "cardPad": return self.theme.layout?.cardPad ?? 14
                default: return self.theme.layout?.density ?? 1
                }
            },
            set: { self.setLayout(key, $0) }
        )
    }

    func radiusBinding(_ key: String) -> Binding<Double> {
        Binding(
            get: {
                switch key {
                case "xl": return self.theme.radius?.xl ?? 18
                case "lg": return self.theme.radius?.lg ?? 14
                case "md": return self.theme.radius?.md ?? 10
                case "sm": return self.theme.radius?.sm ?? 7
                default: return self.theme.radius?.shell ?? 14
                }
            },
            set: { self.setRadius(key, $0) }
        )
    }
}

struct ThemeView: View {
    @ObservedObject var app: AppState
    @StateObject private var draft: ThemeDraft
    @StateObject private var jsonBox = JsonBox()

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]
    private let colorKeys: [(String, String)] = [
        ("accent", "主强调色"), ("accent2", "次强调色"), ("accentHi", "高亮"),
        ("shell", "窗口底色"), ("sidebar", "侧栏底色"), ("card", "卡片颜色"),
        ("text", "主文字"), ("textDim", "次文字"), ("textDimmer", "弱文字"),
        ("border", "描边")
    ]

    init(app: AppState) {
        self.app = app
        _draft = StateObject(wrappedValue: ThemeDraft(theme: app.activeTheme, onChange: { app.previewTheme($0) }))
    }

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 8) {
                Text("外观工作室").font(.system(size: 16, weight: .semibold)).foregroundStyle(app.textColor)
                Text("颜色、透明度、圆角、布局都可以改；保存后写入共享 theme.json。元素点选与自定义 CSS 属于 WebView 能力，原生端用令牌 + JSON 覆盖。")
                    .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                HStack(spacing: 8) {
                    Button("保存主题") { app.saveTheme(draft.theme) }
                        .buttonStyle(PrimaryButtonStyle(color: app.accent))
                    Button("恢复默认") {
                        let t = AppState.fallbackTheme()
                        draft.setTheme(t)
                        app.saveTheme(t)
                    }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.dimText)
                    Spacer()
                    Text(draft.theme.name ?? "未命名").font(.system(size: 10, design: .monospaced)).foregroundStyle(app.dimText)
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 9) {
                Text("预设").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(ThemePresets.all) { p in
                        Button {
                            let t = AppState.theme(from: p)
                            draft.setTheme(t)
                            app.saveTheme(t)
                        } label: {
                            HStack(spacing: 5) {
                                ForEach(p.swatches, id: \.self) { c in
                                    Circle().fill(Color(hex: c)).frame(width: 15, height: 15)
                                }
                                Text(p.name).font(.system(size: 10.5)).foregroundStyle(app.textColor)
                                Spacer()
                                if draft.theme.id == p.id { Image(systemName: "checkmark").font(.system(size: 9)).foregroundStyle(app.accent) }
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(app.card))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(app.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("主题市场").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                    Spacer()
                    Button("加载") { app.loadMarket() }
                        .buttonStyle(.borderless).font(.system(size: 10)).foregroundStyle(app.accent)
                }
                if app.marketThemes.isEmpty {
                    Text("点击加载，从 glassmc.shuan.uk/themes 拉取。").font(.system(size: 10)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.marketThemes) { m in
                        HStack(spacing: 6) {
                            HStack(spacing: 3) {
                                ForEach(m.swatches, id: \.self) { c in Circle().fill(Color(hex: c)).frame(width: 12, height: 12) }
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.name).font(.system(size: 10.5)).foregroundStyle(app.textColor)
                                Text("\(m.author) · \(m.description)").font(.system(size: 9)).foregroundStyle(app.dimText).lineLimit(1)
                            }
                            Spacer()
                            Button("套用") { app.applyMarketTheme(m.id) }
                                .buttonStyle(.borderless).font(.system(size: 10)).foregroundStyle(app.accent)
                        }
                    }
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 11) {
                Text("颜色").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 8)], spacing: 7) {
                    ForEach(colorKeys, id: \.0) { key, label in
                        HStack(spacing: 7) {
                            ColorPicker("", selection: draft.colorBinding(key), supportsOpacity: false)
                                .labelsHidden().frame(width: 26)
                            Text(label).font(.system(size: 10.5)).foregroundStyle(app.dimText)
                            Spacer()
                            Text(draft.colorHex(key)).font(.system(size: 9, design: .monospaced)).foregroundStyle(app.dimText)
                        }
                    }
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 10) {
                Text("透明度与尺寸").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                sliderRow("窗口不透明度", draft.alphaBinding("shell"), 0...1, format: "%.2f")
                sliderRow("侧栏不透明度", draft.alphaBinding("sidebar"), 0...1, format: "%.2f")
                sliderRow("卡片不透明度", draft.alphaBinding("card"), 0...0.5, format: "%.2f")
                sliderRow("整体玻璃系数", draft.alphaBinding("glass"), 0...1, format: "%.2f")
                sliderRow("侧栏宽度", draft.layoutBinding("sidebarWidth"), 56...360, format: "%.0f")
                sliderRow("标题栏高度", draft.layoutBinding("titlebarHeight"), 32...80, format: "%.0f")
                sliderRow("大圆角", draft.radiusBinding("lg"), 0...40, format: "%.0f")
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("完整 JSON").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                    Spacer()
                    Button("导出") { jsonBox.text = (try? JSONEncoder.pretty.encode(draft.theme)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
                        .buttonStyle(.borderless).font(.system(size: 10)).foregroundStyle(app.dimText)
                    Button("导入") {
                        if let t = try? JSONDecoder().decode(Theme.self, from: Data(jsonBox.text.utf8)) {
                            draft.setTheme(t); app.saveTheme(t)
                        }
                    }
                    .buttonStyle(.borderless).font(.system(size: 10)).foregroundStyle(app.dimText)
                }
                TextEditor(text: Binding(get: { jsonBox.text }, set: { jsonBox.text = $0 }))
                    .font(.system(size: 10, design: .monospaced))
                    .frame(minHeight: 160)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: "#121212").opacity(0.18)))
            }
        }
    }

    private func sliderRow(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, format: String) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.system(size: 10.5)).foregroundStyle(app.dimText).frame(width: 88, alignment: .leading)
            Slider(value: value, in: range).tint(app.accent)
            Text(String(format: format, value.wrappedValue)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText).frame(width: 38, alignment: .trailing)
        }
    }
}

final class JsonBox: ObservableObject {
    @Published var text: String = ""
}

extension JSONEncoder {
    static var pretty: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}

// MARK: - 安装

struct InstallView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 8) {
                Text("安装游戏").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                Text("从官方清单读取正式版；安装由共享核心执行，四端同一套下载与校验。")
                    .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                HStack(spacing: 8) {
                    Button("刷新远程版本") { app.loadRemote() }
                        .buttonStyle(PrimaryButtonStyle(color: app.accent))
                        .disabled(app.remoteLoading)
                    if app.remoteLoading { ProgressView().controlSize(.small) }
                    Spacer()
                    Text("\(app.remoteVersions.count) 个正式版")
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(app.dimText)
                }
                .padding(.top, 4)
            }
        }

        if app.installTask != nil || app.installProgress > 0 {
            GlassCard(app: app) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(app.installTask == nil ? "安装结束" : "正在安装")
                            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                        Spacer()
                        if app.installTask != nil {
                            Button("取消") { app.cancelInstall() }
                                .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(.red)
                        }
                    }
                    ProgressView(value: min(max(app.installProgress, 0), 1))
                        .tint(app.accent)
                    Text(app.installLabel).font(.system(size: 10.5)).foregroundStyle(app.dimText).lineLimit(2)
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("正式版").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                    Spacer()
                    TextField("搜索版本", text: Binding(get: { app.remoteQuery }, set: { app.remoteQuery = $0 }))
                        .textFieldStyle(.plain)
                        .font(.system(size: 10.5))
                        .foregroundStyle(app.textColor)
                        .frame(width: 150)
                }
                if app.remoteVersions.isEmpty {
                    Text(app.remoteLoading ? "正在读取版本清单…" : "还没有读取清单。")
                        .font(.system(size: 11)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.filteredRemote) { v in
                        HStack(spacing: 8) {
                            Image(systemName: "shippingbox").font(.system(size: 11)).foregroundStyle(app.dimText).frame(width: 16)
                            Text(v.id).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(app.textColor)
                            Spacer()
                            if app.boot?.installed.contains(where: { $0.id == v.id }) == true {
                                Text("已安装").font(.system(size: 9.5)).foregroundStyle(app.dimText)
                                Button("重装") { app.install(v.id) }
                                    .buttonStyle(.borderless)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(app.accent)
                                    .disabled(app.installTask != nil)
                                Button("删除") { app.deleteVersion(v.id) }
                                    .buttonStyle(.borderless)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.red)
                                    .disabled(app.installTask != nil)
                            } else {
                                Button("安装") { app.install(v.id) }
                                    .buttonStyle(.borderless)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(app.accent)
                                    .disabled(app.installTask != nil)
                            }
                        }
                        .padding(.vertical, 4)
                        Divider().opacity(0.35)
                    }
                    if app.filteredRemote.count < app.remoteVersions.count {
                        Button("显示更多") { app.loadMoreRemote() }
                            .buttonStyle(.borderless)
                            .font(.system(size: 10.5))
                            .foregroundStyle(app.accent)
                    }
                }
            }
        }
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 7) {
                Text("安装加载器").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                HStack(spacing: 8) {
                    Picker("游戏版本", selection: Binding(get: { app.loaderGame }, set: { app.loaderGame = $0 })) {
                        ForEach(app.boot?.installed ?? []) { v in Text(v.id).tag(v.id) }
                    }
                    .labelsHidden().frame(width: 150)
                    Picker("加载器", selection: Binding(get: { app.loaderKind }, set: { app.loaderKind = $0 })) {
                        Text("Fabric").tag("fabric")
                        Text("Quilt").tag("quilt")
                        Text("NeoForge").tag("neoforge")
                        Text("Forge").tag("forge")
                    }
                    .labelsHidden().frame(width: 130)
                    Button(app.loaderLoading ? "读取中…" : "查询版本") { app.loadLoaderVersions() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                        .disabled(app.loaderLoading || app.loaderGame.isEmpty)
                }
                if !app.loaderVersions.isEmpty {
                    HStack(spacing: 8) {
                        Picker("加载器版本", selection: Binding(get: { app.loaderVersion }, set: { app.loaderVersion = $0 })) {
                            ForEach(app.loaderVersions, id: \.self) { v in Text(v).tag(v) }
                        }
                        .labelsHidden().frame(width: 190)
                        Button("安装加载器") { app.installLoader() }
                            .buttonStyle(PrimaryButtonStyle(color: app.accent))
                            .disabled(app.installTask != nil)
                    }
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Java 运行环境").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                if let java = app.boot?.java, !java.isEmpty {
                    ForEach(java) { j in
                        HStack {
                            Text("Java \(j.version)").font(.system(size: 11)).foregroundStyle(app.textColor)
                            Text(j.vendor).font(.system(size: 10)).foregroundStyle(app.dimText)
                            Spacer()
                            Text(j.path).font(.system(size: 9, design: .monospaced)).foregroundStyle(app.dimText).lineLimit(1)
                            Button("移除") { app.removeJava(j.version) }
                                .buttonStyle(.borderless).font(.system(size: 9.5)).foregroundStyle(.red)
                                .disabled(app.installTask != nil)
                        }
                    }
                } else {
                    Text("还没有检测到 Java。").font(.system(size: 10.5)).foregroundStyle(app.dimText)
                }
                HStack(spacing: 6) {
                    ForEach(app.javaCandidates) { c in
                        Button(c.installed ? "Java \(c.feature) 已装" : "安装 Java \(c.feature)") {
                            app.installJava(c.feature)
                        }
                        .buttonStyle(.borderless)
                        .font(.system(size: 10.5))
                        .foregroundStyle(c.installed ? app.dimText : app.accent)
                        .disabled(c.installed || app.installTask != nil)
                    }
                }
            }
        }
        .onAppear {
            app.loadRemote()
            app.loadJavaCandidates()
        }
    }
}


// MARK: - 模组

struct ModsView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("模组").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Text(app.selectedVersion.isEmpty ? "先选择版本" : app.selectedVersion)
                        .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                }
                Spacer()
                Button("刷新") { app.loadMods() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.accent)
            }
        }
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Modrinth 搜索").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                HStack(spacing: 6) {
                    TextField("搜索模组", text: Binding(get: { app.mrQuery }, set: { app.mrQuery = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 11))
                        .foregroundStyle(app.textColor).frame(width: 180)
                    TextField("游戏版本", text: Binding(get: { app.mrGame }, set: { app.mrGame = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5))
                        .foregroundStyle(app.dimText).frame(width: 90)
                    Picker("", selection: Binding(get: { app.mrLoader }, set: { app.mrLoader = $0 })) {
                        Text("Fabric").tag("fabric"); Text("Quilt").tag("quilt")
                        Text("NeoForge").tag("neoforge"); Text("Forge").tag("forge")
                    }.labelsHidden().frame(width: 120)
                    Button(app.mrLoading ? "搜索中…" : "搜索") { app.searchMods() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                        .disabled(app.mrLoading)
                }
                if !app.mrHits.isEmpty {
                    Text("找到 \(app.mrTotal) 个结果").font(.system(size: 9.5)).foregroundStyle(app.dimText)
                    ForEach(app.mrHits.prefix(8)) { hit in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(hit.title).font(.system(size: 11)).foregroundStyle(app.textColor).lineLimit(1)
                                Text(hit.description).font(.system(size: 9.5)).foregroundStyle(app.dimText).lineLimit(1)
                            }
                            Spacer()
                            Button("安装") { app.installMod(hit) }
                                .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                                .disabled(app.installTask != nil || app.selectedVersion.isEmpty)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                if app.mods.isEmpty {
                    Text("没有模组，或还没读取。").font(.system(size: 11)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.mods) { mod in
                        HStack(spacing: 8) {
                            Toggle("", isOn: Binding(get: { mod.enabled }, set: { app.toggleMod(mod, enabled: $0) }))
                                .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mod.name.isEmpty ? mod.fileName : mod.name)
                                    .font(.system(size: 11.5)).foregroundStyle(app.textColor)
                                Text("\(mod.fileName) · \(mod.version) · \(mod.size / 1024) KB")
                                    .font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText).lineLimit(1)
                            }
                            Spacer()
                            Button("删除") { app.deleteMod(mod) }
                                .buttonStyle(.borderless).font(.system(size: 10)).foregroundStyle(.red)
                        }
                        .padding(.vertical, 3)
                        Divider().opacity(0.35)
                    }
                }
            }
        }
        .onAppear { app.loadMods() }
    }
}


// MARK: - 存档

struct SavesView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("存档").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Text(app.selectedVersion.isEmpty ? "先选择版本" : app.selectedVersion)
                        .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                }
                Spacer()
                Button("刷新") { app.loadSaves() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.accent)
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                Text("世界").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                if app.saves.isEmpty {
                    Text("没有存档，或还没读取。").font(.system(size: 11)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.saves) { w in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.name).font(.system(size: 11.5)).foregroundStyle(app.textColor)
                                Text("\(String(format: "%.1f", w.playHours)) 小时 · \(w.sizeBytes / 1024 / 1024) MB")
                                    .font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                            }
                            Spacer()
                            Button("备份") { app.backupWorld(w) }
                                .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                                .disabled(app.busy)
                        }
                        .padding(.vertical, 3)
                        Divider().opacity(0.35)
                    }
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                Text("备份").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                if app.backups.isEmpty {
                    Text("还没有备份。").font(.system(size: 11)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.backups) { b in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.label.isEmpty ? b.world : b.label).font(.system(size: 11)).foregroundStyle(app.textColor)
                                Text(Date(timeIntervalSince1970: TimeInterval(b.created)).formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 9.5)).foregroundStyle(app.dimText)
                            }
                            Spacer()
                            Button("还原") { app.restoreBackup(b) }
                                .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                                .disabled(app.busy)
                            Button("删除") { app.deleteBackup(b) }
                                .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(.red)
                        }
                        .padding(.vertical, 3)
                        Divider().opacity(0.35)
                    }
                }
            }
        }
        .onAppear { app.loadSaves() }
    }
}


// MARK: - 整合包

struct PacksView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 7) {
                Text("整合包").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                HStack(spacing: 6) {
                    TextField("粘贴 .mrpack 路径", text: Binding(get: { app.packPath }, set: { app.packPath = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(app.textColor)
                    Button("检查") { app.inspectPack() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                    Button("导入") { app.importPack() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                        .disabled(app.installTask != nil)
                }
                if let p = app.packInfo {
                    Text("\(p.name) · MC \(p.dependencies["minecraft"] ?? "?") · \(p.dependencies.count) 个依赖")
                        .font(.system(size: 10)).foregroundStyle(app.dimText)
                }
                Button("导出当前版本为 .mrpack") { app.exportPack() }
                    .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                    .disabled(app.selectedVersion.isEmpty)
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                Text("已导入").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                if app.packs.isEmpty {
                    Text("还没有导入整合包。").font(.system(size: 11)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.packs) { p in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.system(size: 11.5)).foregroundStyle(app.textColor)
                                Text("\(p.gameVersion) · \(p.loader) \(p.loaderVersion) · \(p.modCount) 个文件")
                                    .font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 3)
                        Divider().opacity(0.35)
                    }
                }
            }
        }
        .onAppear { app.loadPacks() }
    }
}


// MARK: - 联机

struct OnlineView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("联机").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Text(app.tc?.ready == true ? "房间服务已就绪" : (app.tc?.preparing == true ? "正在准备…" : "未启动"))
                        .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                }
                Spacer()
                Button("刷新") { app.loadOnline() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.accent)
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                if let tc = app.tc {
                    Text("Terracotta \(tc.version)").font(.system(size: 11.5)).foregroundStyle(app.textColor)
                    if let p = tc.port { Text("本地端口 \(p)").font(.system(size: 10)).foregroundStyle(app.dimText) }
                    if let e = tc.error, !e.isEmpty { Text(e).font(.system(size: 10)).foregroundStyle(.red) }
                    if tc.preparing { Text(tc.prepareText).font(.system(size: 10)).foregroundStyle(app.dimText) }
                }
                HStack(spacing: 6) {
                    Button(app.tcBusy ? "处理中…" : "启动/刷新隧道") { app.tcRefresh() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                        .disabled(app.tcBusy)
                    Button("创建房间") { app.tcCreateRoom() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                        .disabled(app.tcBusy || app.tc?.ready != true)
                    Button("退出") { app.tcLeave() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(.red)
                        .disabled(app.tcBusy)
                }
                HStack(spacing: 6) {
                    TextField("房间码", text: Binding(get: { app.tcRoom }, set: { app.tcRoom = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(app.textColor).frame(width: 160)
                    Button("加入房间") { app.tcJoinRoom(app.tcRoom) }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                        .disabled(app.tcBusy || app.tc?.ready != true || app.tcRoom.isEmpty)
                }
            }
        }
        .onAppear { app.loadOnline() }
    }
}

// MARK: - 诊断

struct DiagnosticsView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("诊断").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Text(app.selectedVersion.isEmpty ? "先选择版本" : app.selectedVersion)
                        .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                }
                Spacer()
                Button("重新扫描") { app.loadDiagnostics() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.accent)
                Button("导出日志") { app.exportLogs() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.accent)
            }
        }

        if let c = app.crash, !c.title.isEmpty {
            GlassCard(app: app) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(c.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                    Text(c.reason).font(.system(size: 10.5)).foregroundStyle(app.dimText)
                    ForEach(c.suggestions, id: \.self) { s in
                        Text("· \(s)").font(.system(size: 10)).foregroundStyle(app.dimText)
                    }
                    if !c.excerpt.isEmpty {
                        Text(c.excerpt).font(.system(size: 9, design: .monospaced)).foregroundStyle(app.dimText)
                            .lineLimit(6)
                    }
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 4) {
                Text("可清理项").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(app.textColor)
                if app.cleanup.isEmpty {
                    Text("没有可清理项。").font(.system(size: 10.5)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.cleanup) { item in
                        HStack {
                            Text(item.description).font(.system(size: 10.5)).foregroundStyle(app.textColor)
                            Spacer()
                            Text("\(item.size / 1024 / 1024) MB").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                        }
                    }
                }
            }
        }
        .onAppear { app.loadDiagnostics() }
    }
}


// MARK: - 服务器

struct ServersView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("服务器").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Spacer()
                    Button("全部 Ping") { app.pingServers() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                }
                HStack(spacing: 6) {
                    TextField("名称", text: Binding(get: { app.serverName }, set: { app.serverName = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5)).foregroundStyle(app.textColor).frame(width: 110)
                    TextField("地址", text: Binding(get: { app.serverAddress }, set: { app.serverAddress = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5)).foregroundStyle(app.textColor).frame(width: 180)
                    TextField("端口", text: Binding(get: { app.serverPort }, set: { app.serverPort = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5)).foregroundStyle(app.dimText).frame(width: 60)
                    Button("添加") { app.addServer() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                }
            }
        }

        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                if app.servers.isEmpty {
                    Text("还没有收藏服务器。").font(.system(size: 11)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.servers) { s in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name.isEmpty ? s.address : s.name).font(.system(size: 11.5)).foregroundStyle(app.textColor)
                                Text("\(s.address):\(s.port) \(s.lastPingMs.map { "· \($0) ms" } ?? "") \(s.playersOnline.map { "· \($0) 人" } ?? "")")
                                    .font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                            }
                            Spacer()
                            Button("删除") { app.removeServer(s.id) }
                                .buttonStyle(.borderless).font(.system(size: 10)).foregroundStyle(.red)
                        }
                        Divider().opacity(0.35)
                    }
                }
            }
        }
        .onAppear { app.loadServers() }
    }
}


// MARK: - FRP 穿透

struct FrpView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("FRP 穿透").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Text(app.frpStatus?.running == true ? "运行中" : "未运行")
                        .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                    Spacer()
                    Button("保存") { app.saveFrp() }.buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                    Button("启动") { app.frpStart() }.buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                    Button("停止") { app.frpStop() }.buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(.red)
                }
                HStack(spacing: 6) {
                    TextField("服务器地址", text: Binding(get: { app.frpConfig.serverAddr }, set: { app.frpConfig.serverAddr = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5)).foregroundStyle(app.textColor).frame(width: 170)
                    TextField("Token", text: Binding(get: { app.frpConfig.token }, set: { app.frpConfig.token = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 10.5)).foregroundStyle(app.textColor).frame(width: 140)
                }
                HStack(spacing: 6) {
                    TextField("远端端口", value: Binding(get: { app.frpConfig.remotePort }, set: { app.frpConfig.remotePort = $0 }), format: .number)
                        .textFieldStyle(.plain).font(.system(size: 10.5)).foregroundStyle(app.dimText).frame(width: 80)
                    TextField("本地端口", value: Binding(get: { app.frpConfig.localPort }, set: { app.frpConfig.localPort = $0 }), format: .number)
                        .textFieldStyle(.plain).font(.system(size: 10.5)).foregroundStyle(app.dimText).frame(width: 80)
                    if let p = app.frpStatus?.pid, app.frpStatus?.running == true {
                        Text("PID \(p)").font(.system(size: 9.5)).foregroundStyle(app.dimText)
                    }
                }
            }
        }
        .onAppear { app.loadFrp() }
    }
}

// MARK: - 调优

struct TuneView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 7) {
                Text("调优").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                if let m = app.memRec {
                    Text("推荐内存 \(m.recommendedGb) GB · \(m.reason)（系统 \(m.systemGb) GB / \(m.modCount) 模组）")
                        .font(.system(size: 10)).foregroundStyle(app.dimText)
                }
                Toggle("低内存模式", isOn: Binding(get: { app.tweaks?.lowMemory ?? false }, set: { app.setTweak("lowMemory", $0) }))
                    .font(.system(size: 11)).foregroundStyle(app.textColor)
                Toggle("智能 GC", isOn: Binding(get: { app.tweaks?.smartGc ?? false }, set: { app.setTweak("smartGc", $0) }))
                    .font(.system(size: 11)).foregroundStyle(app.textColor)
                Toggle("触控模式", isOn: Binding(get: { app.tweaks?.touchMode ?? false }, set: { app.setTweak("touchMode", $0) }))
                    .font(.system(size: 11)).foregroundStyle(app.textColor)
                if let t = app.tweaks, !t.prelaunchScript.isEmpty {
                    Text(t.prelaunchScript).font(.system(size: 9, design: .monospaced)).foregroundStyle(app.dimText).lineLimit(4)
                }
            }
        }
        .onAppear { app.loadTweaks() }
    }
}

// MARK: - 社区分享

struct CommunityView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("社区分享").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Spacer()
                    Button("复制分享文案") { app.copyText(app.shareText) }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                }
                Text(app.shareText.isEmpty ? "选择版本后生成分享文案。" : app.shareText)
                    .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(app.textColor)
                    .textSelection(.enabled)
                    .lineLimit(8)
            }
        }
        .onAppear { app.loadCommunity() }
    }
}

// MARK: - 更新

struct UpdateView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("更新").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                    Spacer()
                    Button("检查更新") { app.checkUpdate() }
                        .buttonStyle(.borderless).font(.system(size: 10.5)).foregroundStyle(app.accent)
                }
                if let u = app.updateInfo {
                    Text("当前 \(u.current) → 最新 \(u.latest)").font(.system(size: 11)).foregroundStyle(app.textColor)
                    Text(u.hasUpdate ? "发现新版本 \(u.assetName)" : "已是最新版本")
                        .font(.system(size: 10.5)).foregroundStyle(app.dimText)
                    if !u.notes.isEmpty {
                        Text(u.notes).font(.system(size: 9.5)).foregroundStyle(app.dimText).lineLimit(10)
                    }
                } else {
                    Text("尚未检查。").font(.system(size: 10.5)).foregroundStyle(app.dimText)
                }
            }
        }
        .onAppear { app.checkUpdate() }
    }
}


// MARK: - 任务

struct TasksView: View {
    @ObservedObject var app: AppState

    var body: some View {
        GlassCard(app: app) {
            HStack {
                Text("任务").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                Spacer()
                Button("刷新") { app.loadTasks() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(app.accent)
            }
        }
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                if app.tasks.isEmpty {
                    Text("没有任务记录。").font(.system(size: 11)).foregroundStyle(app.dimText)
                } else {
                    ForEach(app.tasks) { t in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.label.isEmpty ? t.method : t.label).font(.system(size: 11)).foregroundStyle(app.textColor)
                                Text("\(t.status) · \(Int(t.frac * 100))% · \(t.done)/\(t.total)")
                                    .font(.system(size: 9.5, design: .monospaced)).foregroundStyle(app.dimText)
                            }
                            Spacer()
                            if t.status == "running" {
                                Button("取消") { app.cancelTask(t.taskId) }
                                    .buttonStyle(.borderless).font(.system(size: 10)).foregroundStyle(.red)
                            }
                        }
                        Divider().opacity(0.35)
                    }
                }
            }
        }
        .onAppear { app.loadTasks() }
    }
}

// MARK: - 关于

struct AboutView: View {
    @ObservedObject var app: AppState

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.5.0"
    }

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 6) {
                Text("GlassMC").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(app.textColor)
                Text("版本 \(version)").font(.system(size: 10.5)).foregroundStyle(app.dimText)
                Text("macOS 原生液态玻璃 Minecraft 启动器").font(.system(size: 10.5)).foregroundStyle(app.dimText)
                Text("共享 Rust 核心 · SwiftUI / AppKit / WinUI 3 / GTK4").font(.system(size: 9.5)).foregroundStyle(app.dimText)
                Text("MIT License").font(.system(size: 9.5)).foregroundStyle(app.dimText)
            }
        }
    }
}
