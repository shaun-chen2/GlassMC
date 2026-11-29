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
        .frame(width: 208)
        .background(app.sidebar.opacity(0.72))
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
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(app.isLight ? 0.05 : 0.28)))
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
                        RoundedRectangle(cornerRadius: 8).fill(v.id == app.selectedVersion ? app.accent.opacity(0.22) : app.card)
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
                    .background(RoundedRectangle(cornerRadius: 12).fill(app.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(v.id == app.selectedVersion ? app.accent.opacity(0.5) : app.border, lineWidth: 1))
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
            .background(RoundedRectangle(cornerRadius: 12).fill(app.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(app.border, lineWidth: 1))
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

struct ThemeView: View {
    @ObservedObject var app: AppState

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 12)]

    var body: some View {
        GlassCard(app: app) {
            VStack(alignment: .leading, spacing: 5) {
                Text("首期先接主题预设").font(.system(size: 13, weight: .semibold)).foregroundStyle(app.textColor)
                Text("完整的设计令牌、元素点选与自定义 CSS 会按共享主题规范继续迁移到四端。")
                    .font(.system(size: 10.5)).foregroundStyle(app.dimText)
            }
        }
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(ThemePresets.all) { p in
                Button { app.applyPreset(p) } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 5) {
                            ForEach(p.swatches, id: \.self) { c in
                                Circle().fill(Color(hex: c)).frame(width: 16, height: 16)
                                    .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
                            }
                            Spacer()
                            if app.selectedTheme.id == p.id {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(app.accent)
                            }
                        }
                        Text(p.name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(app.textColor)
                        Text(p.mode == "light" ? "浅色" : "深色").font(.system(size: 10)).foregroundStyle(app.dimText)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(app.selectedTheme.id == p.id ? app.accent.opacity(0.14) : app.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(app.selectedTheme.id == p.id ? app.accent.opacity(0.55) : app.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
