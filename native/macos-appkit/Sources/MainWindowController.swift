import AppKit

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

private func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor, mono: Bool = false) -> NSTextField {
    let l = NSTextField(labelWithString: text)
    l.font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
    l.textColor = color
    l.lineBreakMode = .byTruncatingTail
    return l
}

final class MainWindowController: NSWindowController, NSWindowDelegate {
    private let store = AppKitStore()
    private var navButtons: [NSButton] = []
    private var pageDoc = FlippedView()
    private var pageScroll: NSScrollView!
    private var titleLabel: NSTextField!
    private var statusLabel: NSTextField!
    private var accountName: NSTextField!
    private var accountType: NSTextField!
    private var refreshButton: NSButton!
    private var sidebarWidthConstraint: NSLayoutConstraint!
    private var installBar: NSProgressIndicator?
    private var installLabelField: NSTextField?

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "GlassMC"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 960, height: 640)
        self.init(window: window)
        window.delegate = self
        build()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func build() {
        guard let window = window, let root = window.contentView else { return }
        root.wantsLayer = true
        root.layer?.backgroundColor = store.shellColor.cgColor

        let sidebar = NSView()
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        sidebar.wantsLayer = true
        sidebar.layer?.backgroundColor = store.sidebarColor.withAlphaComponent(0.72).cgColor
        root.addSubview(sidebar)

        let content = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(content)

        let widthC = sidebar.widthAnchor.constraint(equalToConstant: store.sidebarWidth)
        sidebarWidthConstraint = widthC
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebar.topAnchor.constraint(equalTo: root.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            widthC,
            content.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            content.topAnchor.constraint(equalTo: root.topAnchor),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])

        buildSidebar(sidebar)

        titleLabel = label("首页", size: 21, weight: .semibold, color: store.textColor)
        statusLabel = label(store.status, size: 11, color: store.dimColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(titleLabel)
        content.addSubview(statusLabel)

        refreshButton = NSButton(title: "刷新", target: self, action: #selector(refresh))
        refreshButton.isBordered = false
        refreshButton.contentTintColor = store.dimColor
        refreshButton.font = .systemFont(ofSize: 12)
        refreshButton.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(refreshButton)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            titleLabel.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            statusLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            statusLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            refreshButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            refreshButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
        ])

        pageScroll = NSScrollView()
        pageScroll.translatesAutoresizingMaskIntoConstraints = false
        pageScroll.hasVerticalScroller = true
        pageScroll.drawsBackground = false
        pageScroll.borderType = .noBorder
        content.addSubview(pageScroll)
        NSLayoutConstraint.activate([
            pageScroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            pageScroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            pageScroll.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 14),
            pageScroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
        ])

        store.onChange = { [weak self] in self?.reload() }
        store.onPreview = { [weak self] in self?.applyPreviewColors() }
        store.start()
        reload()
    }

    private func buildSidebar(_ sidebar: NSView) {
        let brand = NSStackView()
        brand.orientation = .horizontal
        brand.spacing = 9
        brand.alignment = .centerY
        brand.translatesAutoresizingMaskIntoConstraints = false
        let mark = NSView()
        mark.wantsLayer = true
        mark.layer?.cornerRadius = 9
        mark.layer?.cornerCurve = .continuous
        mark.layer?.backgroundColor = store.accent.cgColor
        mark.translatesAutoresizingMaskIntoConstraints = false
        mark.widthAnchor.constraint(equalToConstant: 28).isActive = true
        mark.heightAnchor.constraint(equalToConstant: 28).isActive = true
        let icon = NSImageView(image: NSImage(systemSymbolName: "cube.transparent", accessibilityDescription: nil)!)
        icon.contentTintColor = .white
        icon.translatesAutoresizingMaskIntoConstraints = false
        mark.addSubview(icon)
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: mark.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: mark.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 14),
            icon.heightAnchor.constraint(equalToConstant: 14),
        ])
        let titleBox = NSStackView(views: [label("GlassMC", size: 14, weight: .semibold, color: store.textColor),
                                           label("Native · AppKit", size: 9.5, color: store.dimColor, mono: true)])
        titleBox.orientation = .vertical
        titleBox.alignment = .leading
        titleBox.spacing = 1
        brand.addArrangedSubview(mark)
        brand.addArrangedSubview(titleBox)
        sidebar.addSubview(brand)
        NSLayoutConstraint.activate([
            brand.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 12),
            brand.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 40),
        ])

        let navStack = NSStackView()
        navStack.orientation = .vertical
        navStack.alignment = .leading
        navStack.spacing = 2
        navStack.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(navStack)
        NSLayoutConstraint.activate([
            navStack.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 8),
            navStack.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -8),
            navStack.topAnchor.constraint(equalTo: brand.bottomAnchor, constant: 22),
        ])

        let items: [(String, String)] = [("首页", "house"), ("版本", "cube.box"), ("安装", "arrow.down.circle"), ("模组", "puzzlepiece.extension"), ("存档", "archivebox"), ("整合包", "shippingbox"), ("联机", "network"), ("服务器", "server.rack"), ("诊断", "stethoscope"), ("穿透", "arrow.triangle.branch"), ("调优", "slider.horizontal.3"), ("社区", "text.bubble"), ("更新", "arrow.triangle.2.circlepath"), ("任务", "list.bullet.rectangle"), ("关于", "info.circle"), ("账号", "person.crop.circle"), ("设置", "gearshape"), ("外观", "paintpalette")]
        for (i, item) in items.enumerated() {
            let b = NSButton(title: item.0, target: self, action: #selector(navClicked(_:)))
            b.tag = i
            b.isBordered = false
            b.alignment = .left
            b.image = NSImage(systemSymbolName: item.1, accessibilityDescription: nil)
            b.imagePosition = .imageLeading
            b.font = .systemFont(ofSize: 12.5)
            b.contentTintColor = store.dimColor
            b.wantsLayer = true
            b.layer?.cornerRadius = 8
            b.layer?.cornerCurve = .continuous
        b.translatesAutoresizingMaskIntoConstraints = false
            b.heightAnchor.constraint(equalToConstant: 34).isActive = true
            b.widthAnchor.constraint(equalToConstant: 192).isActive = true
            navButtons.append(b)
            navStack.addArrangedSubview(b)
        }

        let account = NSView()
        account.wantsLayer = true
        account.layer?.cornerRadius = 9
        account.layer?.cornerCurve = .continuous
        account.layer?.backgroundColor = store.cardColor.cgColor
        account.layer?.borderColor = store.borderColor.cgColor
        account.layer?.borderWidth = 1
        account.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(account)
        NSLayoutConstraint.activate([
            account.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 12),
            account.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -12),
            account.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -12),
            account.heightAnchor.constraint(equalToConstant: 46),
        ])
        accountName = label("—", size: 12, weight: .medium, color: store.textColor)
        accountType = label("—", size: 9.5, color: store.dimColor)
        accountName.translatesAutoresizingMaskIntoConstraints = false
        accountType.translatesAutoresizingMaskIntoConstraints = false
        account.addSubview(accountName)
        account.addSubview(accountType)
        NSLayoutConstraint.activate([
            accountName.leadingAnchor.constraint(equalTo: account.leadingAnchor, constant: 34),
            accountName.topAnchor.constraint(equalTo: account.topAnchor, constant: 8),
            accountType.leadingAnchor.constraint(equalTo: accountName.leadingAnchor),
            accountType.topAnchor.constraint(equalTo: accountName.bottomAnchor, constant: 1),
        ])
        let avatar = NSView()
        avatar.wantsLayer = true
        avatar.layer?.cornerRadius = 15
        avatar.layer?.cornerCurve = .continuous
        avatar.layer?.backgroundColor = store.accent.withAlphaComponent(0.25).cgColor
        avatar.translatesAutoresizingMaskIntoConstraints = false
        account.addSubview(avatar)
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: account.leadingAnchor, constant: 8),
            avatar.centerYAnchor.constraint(equalTo: account.centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 30),
            avatar.heightAnchor.constraint(equalToConstant: 30),
        ])
    }

    @objc private func navClicked(_ sender: NSButton) {
        store.page = sender.tag
        reload()
    }

    @objc private func refresh() {
        if store.running { store.killGame() } else { store.start() }
    }

    private func applyPreviewColors() {
        guard let window = window else { return }
        window.backgroundColor = store.shellColor
        window.contentView?.layer?.backgroundColor = store.shellColor.cgColor
        if let c = sidebarWidthConstraint { c.constant = store.sidebarWidth }
        titleLabel?.textColor = store.textColor
        statusLabel?.textColor = store.dimColor
        refreshButton?.contentTintColor = store.running ? .systemRed : store.dimColor
        accountName?.textColor = store.textColor
        accountType?.textColor = store.dimColor
        if let c = sidebarWidthConstraint { c.constant = store.sidebarWidth }
        installBar?.doubleValue = store.installProgress * 100
        installLabelField?.stringValue = store.installLabel
    }

    private func reload() {
        guard let window = window else { return }
        window.backgroundColor = store.shellColor
        window.contentView?.layer?.backgroundColor = store.shellColor.cgColor
        titleLabel.stringValue = ["首页", "版本", "安装", "模组", "存档", "整合包", "联机", "服务器", "诊断", "穿透", "调优", "社区", "更新", "任务", "关于", "账号", "设置", "外观"][store.page]
        titleLabel.textColor = store.textColor
        statusLabel.stringValue = store.status
        statusLabel.textColor = store.dimColor
        refreshButton.title = store.running ? "结束游戏" : "刷新"
        refreshButton.contentTintColor = store.running ? .systemRed : store.dimColor
        navButtons.enumerated().forEach { i, b in
            let active = i == store.page
            b.layer?.backgroundColor = active ? store.accent.withAlphaComponent(0.16).cgColor : NSColor.clear.cgColor
            b.contentTintColor = active ? store.textColor : store.dimColor
            b.font = .systemFont(ofSize: 12.5, weight: active ? .semibold : .regular)
        }
        accountName.stringValue = store.boot?.activeAccount?.username ?? "—"
        accountType.stringValue = store.boot?.activeAccount.map { $0.type == "offline" ? "离线账号" : $0.type } ?? "—"

        pageDoc.removeFromSuperview()
        pageDoc = FlippedView()
        pageDoc.translatesAutoresizingMaskIntoConstraints = false
        let page = buildPage()
        page.translatesAutoresizingMaskIntoConstraints = false
        pageDoc.addSubview(page)
        NSLayoutConstraint.activate([
            page.leadingAnchor.constraint(equalTo: pageDoc.leadingAnchor, constant: 22),
            page.trailingAnchor.constraint(equalTo: pageDoc.trailingAnchor, constant: -22),
            page.topAnchor.constraint(equalTo: pageDoc.topAnchor, constant: 0),
            page.bottomAnchor.constraint(equalTo: pageDoc.bottomAnchor, constant: -22),
        ])
        pageScroll.documentView = pageDoc
        pageDoc.widthAnchor.constraint(equalTo: pageScroll.contentView.widthAnchor).isActive = true
    }

    private func card(_ content: NSView) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.cornerRadius = 14
        v.layer?.cornerCurve = .continuous
        v.layer?.backgroundColor = store.cardColor.cgColor
        v.layer?.borderColor = store.borderColor.cgColor
        v.layer?.borderWidth = 1
        content.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: v.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -14),
        ])
        return v
    }

    private func addFull(_ view: NSView, to stack: NSStackView) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func buildPage() -> NSView {
        switch store.page {
        case 0: return homePage()
        case 1: return versionsPage()
        case 2: return installPage()
        case 3: return modsPage()
        case 4: return savesPage()
        case 5: return packsPage()
        case 6: return onlinePage()
        case 7: return serversPage()
        case 8: return diagnosticsPage()
        case 9: return frpPage()
        case 10: return tunePage()
        case 11: return communityPage()
        case 12: return updatePage()
        case 13: return tasksPage()
        case 14: return aboutPage()
        case 15: return accountsPage()
        case 16: return settingsPage()
        default: return themePage()
        }
    }

    private func homePage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14

        let heroStack = NSStackView()
        heroStack.orientation = .vertical
        heroStack.alignment = .leading
        heroStack.spacing = 6
        heroStack.addArrangedSubview(label("READY TO LAUNCH", size: 10, weight: .medium, color: store.accent.withAlphaComponent(0.85), mono: true))
        heroStack.addArrangedSubview(label(store.selectedVersion.isEmpty ? "选一个版本开始" : store.selectedVersion, size: 28, weight: .bold, color: store.textColor))
        if let v = store.boot?.installed.first(where: { $0.id == store.selectedVersion }) {
            heroStack.addArrangedSubview(label("\(LoaderName.display(v.loader)) · \(v.mods) 个模组 · \(v.missingLibs == 0 ? "依赖完整" : "缺 \(v.missingLibs) 个库")", size: 11.5, color: store.dimColor))
        }
        let launch = NSButton(title: store.busy ? "处理中…" : "启动游戏", target: self, action: #selector(launchGame))
        launch.bezelStyle = .rounded
        launch.contentTintColor = store.accent
        launch.isEnabled = !store.busy && !store.selectedVersion.isEmpty
        heroStack.addArrangedSubview(launch)
        addFull(card(heroStack), to: stack)

        let stats = NSStackView()
        stats.orientation = .horizontal
        stats.spacing = 12
        stats.distribution = .fillEqually
        let mods = store.boot?.installed.reduce(0) { $0 + $1.mods } ?? 0
        for (v, l) in [("\(store.boot?.installed.count ?? 0)", "已装版本"), ("\(mods)", "模组总数"), ("\(store.boot?.java.count ?? 0)", "可用 Java"), ("\(Int(store.memoryGB)) GB", "分配内存")] {
            stats.addArrangedSubview(stat(v, l))
        }
        addFull(stats, to: stack)

        let logStack = NSStackView()
        logStack.orientation = .vertical
        logStack.alignment = .leading
        logStack.spacing = 7
        let logHead = NSStackView(views: [label("启动日志", size: 12.5, weight: .semibold, color: store.textColor), label("game-latest.log", size: 9.5, color: store.dimColor, mono: true)])
        logHead.orientation = .horizontal
        logHead.spacing = 10
        logStack.addArrangedSubview(logHead)
        let text = NSTextView()
        text.isEditable = false
        text.drawsBackground = false
        text.textColor = store.textColor.withAlphaComponent(0.82)
        text.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        text.string = store.logText.isEmpty ? "还没有启动日志。" : store.logText
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = text
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 170).isActive = true
        scroll.widthAnchor.constraint(greaterThanOrEqualToConstant: 400).isActive = true
        logStack.addArrangedSubview(scroll)
        addFull(card(logStack), to: stack)
        return stack
    }

    private func stat(_ value: String, _ name: String) -> NSView {
        let s = NSStackView()
        s.orientation = .vertical
        s.alignment = .leading
        s.spacing = 4
        s.addArrangedSubview(label(value, size: 23, weight: .semibold, color: store.textColor))
        s.addArrangedSubview(label(name, size: 11.5, color: store.dimColor))
        let box = NSView()
        box.wantsLayer = true
        box.layer?.cornerRadius = 12
        box.layer?.cornerCurve = .continuous
        box.layer?.backgroundColor = store.cardColor.cgColor
        box.layer?.borderColor = store.borderColor.cgColor
        box.layer?.borderWidth = 1
        s.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(s)
        NSLayoutConstraint.activate([
            s.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 14),
            s.trailingAnchor.constraint(lessThanOrEqualTo: box.trailingAnchor, constant: -14),
            s.topAnchor.constraint(equalTo: box.topAnchor, constant: 12),
            s.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12),
            box.heightAnchor.constraint(equalToConstant: 74),
        ])
        return box
    }

    private func versionsPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        guard let versions = store.boot?.installed, !versions.isEmpty else {
            stack.addArrangedSubview(card(label("还没有安装任何版本。", size: 12, color: store.dimColor)))
            return stack
        }
        for v in versions {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10
            let nameBox = NSStackView(views: [label(v.id, size: 13, weight: .medium, color: store.textColor),
                                              label("\(LoaderName.display(v.loader)) · \(v.mods) 模组 · \(v.isolated ? "隔离实例" : "共享目录")", size: 10.5, color: store.dimColor)])
            nameBox.orientation = .vertical
            nameBox.alignment = .leading
            nameBox.spacing = 2
            row.addArrangedSubview(nameBox)
            row.addArrangedSubview(NSView())
            if !v.jarOk { row.addArrangedSubview(label("缺主 jar", size: 10, color: .systemRed)) }
            if v.missingLibs > 0 { row.addArrangedSubview(label("缺 \(v.missingLibs) 库", size: 10, color: .systemOrange)) }
            let choose = NSButton(title: v.id == store.selectedVersion ? "已选择" : "选择", target: self, action: #selector(chooseVersion(_:)))
            choose.tag = versions.firstIndex(where: { $0.id == v.id }) ?? 0
            choose.bezelStyle = .rounded
            row.addArrangedSubview(choose)
            addFull(card(row), to: stack)
        }
        return stack
    }

    private func installPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12

        let head = NSStackView()
        head.orientation = .vertical
        head.alignment = .leading
        head.spacing = 4
        head.addArrangedSubview(label("安装游戏", size: 18, weight: .semibold, color: store.textColor))
        head.addArrangedSubview(label("从官方清单读取正式版；安装由共享核心执行，四端同一套下载与校验。", size: 10.5, color: store.dimColor))
        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.spacing = 8
        let refresh = NSButton(title: "刷新远程版本", target: self, action: #selector(loadRemote))
        refresh.bezelStyle = .rounded
        actions.addArrangedSubview(refresh)
        if store.remoteLoading {
            let sp = NSProgressIndicator()
            sp.style = .spinning
            sp.startAnimation(nil)
            actions.addArrangedSubview(sp)
        }
        actions.addArrangedSubview(label("\(store.remoteVersions.count) 个正式版", size: 10, color: store.dimColor))
        head.addArrangedSubview(actions)
        addFull(card(head), to: stack)

        if store.installTask != nil || store.installProgress > 0 {
            let pbox = NSStackView()
            pbox.orientation = .vertical
            pbox.alignment = .leading
            pbox.spacing = 6
            let ph = NSStackView()
            ph.orientation = .horizontal
            ph.spacing = 8
            ph.addArrangedSubview(label(store.installTask == nil ? "安装结束" : "正在安装", size: 12, weight: .semibold, color: store.textColor))
            if store.installTask != nil {
                let cancel = NSButton(title: "取消", target: self, action: #selector(cancelInstall))
                cancel.bezelStyle = .rounded
                ph.addArrangedSubview(cancel)
            }
            pbox.addArrangedSubview(ph)
            let bar = NSProgressIndicator()
            bar.style = .bar
            bar.isIndeterminate = false
            bar.minValue = 0
            bar.maxValue = 100
            bar.doubleValue = store.installProgress * 100
            bar.translatesAutoresizingMaskIntoConstraints = false
            bar.widthAnchor.constraint(equalToConstant: 420).isActive = true
            pbox.addArrangedSubview(bar)
            let lab = label(store.installLabel, size: 10, color: store.dimColor)
            pbox.addArrangedSubview(lab)
            installBar = bar
            installLabelField = lab
            addFull(card(pbox), to: stack)
        }

        let loaderBox = NSStackView()
        loaderBox.orientation = .vertical
        loaderBox.alignment = .leading
        loaderBox.spacing = 5
        loaderBox.addArrangedSubview(label("安装加载器", size: 12, weight: .semibold, color: store.textColor))
        let lrow = NSStackView()
        lrow.orientation = .horizontal
        lrow.spacing = 6
        let gamePopup = NSPopUpButton()
        for v in store.boot?.installed ?? [] { gamePopup.addItem(withTitle: v.id) }
        if let i = (store.boot?.installed ?? []).firstIndex(where: { $0.id == store.loaderGame }) { gamePopup.selectItem(at: i) }
        gamePopup.target = self; gamePopup.action = #selector(loaderGameChanged(_:))
        lrow.addArrangedSubview(gamePopup)
        let kindPopup = NSPopUpButton()
        let kinds = ["fabric", "quilt", "neoforge", "forge"]
        for k in kinds { kindPopup.addItem(withTitle: k) }
        if let i = kinds.firstIndex(of: store.loaderKind) { kindPopup.selectItem(at: i) }
        kindPopup.target = self; kindPopup.action = #selector(loaderKindChanged(_:))
        lrow.addArrangedSubview(kindPopup)
        let query = NSButton(title: store.loaderLoading ? "读取中…" : "查询版本", target: self, action: #selector(queryLoaders))
        query.bezelStyle = .rounded
        query.isEnabled = !store.loaderLoading && !store.loaderGame.isEmpty
        lrow.addArrangedSubview(query)
        loaderBox.addArrangedSubview(lrow)
        if !store.loaderVersions.isEmpty {
            let vrow = NSStackView()
            vrow.orientation = .horizontal
            vrow.spacing = 6
            let verPopup = NSPopUpButton()
            for v in store.loaderVersions { verPopup.addItem(withTitle: v) }
            if let i = store.loaderVersions.firstIndex(of: store.loaderVersion) { verPopup.selectItem(at: i) }
            verPopup.target = self; verPopup.action = #selector(loaderVersionChanged(_:))
            vrow.addArrangedSubview(verPopup)
            let install = NSButton(title: "安装加载器", target: self, action: #selector(installLoaderAction))
            install.bezelStyle = .rounded
            install.isEnabled = store.installTask == nil
            vrow.addArrangedSubview(install)
            loaderBox.addArrangedSubview(vrow)
        }
        addFull(card(loaderBox), to: stack)

        let javaBox = NSStackView()
        javaBox.orientation = .vertical
        javaBox.alignment = .leading
        javaBox.spacing = 5
        javaBox.addArrangedSubview(label("Java 运行环境", size: 12, weight: .semibold, color: store.textColor))
        if let java = store.boot?.java, !java.isEmpty {
            for j in java {
                let jr = NSStackView()
                jr.orientation = .horizontal
                jr.spacing = 6
                jr.addArrangedSubview(label("Java \(j.version) · \(j.vendor) · \(j.path)", size: 10, color: store.dimColor))
                let rm = NSButton(title: "移除", target: self, action: #selector(removeJavaAction(_:)))
                rm.bezelStyle = .rounded
                rm.tag = j.version
                jr.addArrangedSubview(rm)
                javaBox.addArrangedSubview(jr)
            }
        } else {
            javaBox.addArrangedSubview(label("还没有检测到 Java。", size: 10, color: store.dimColor))
        }
        store.loadJavaCandidates()
        let jrow = NSStackView()
        jrow.orientation = .horizontal
        jrow.spacing = 6
        for c in store.javaCandidates {
            let b = NSButton(title: c.installed ? "Java \(c.feature) 已装" : "安装 Java \(c.feature)", target: self, action: #selector(installJava(_:)))
            b.bezelStyle = .rounded
            b.tag = c.feature
            b.isEnabled = !c.installed && store.installTask == nil
            jrow.addArrangedSubview(b)
        }
        javaBox.addArrangedSubview(jrow)
        addFull(card(javaBox), to: stack)

        let listBox = NSStackView()
        listBox.orientation = .vertical
        listBox.alignment = .leading
        listBox.spacing = 5
        let listHead = NSStackView()
        listHead.orientation = .horizontal
        listHead.spacing = 8
        listHead.addArrangedSubview(label("正式版", size: 12, weight: .semibold, color: store.textColor))
        let search = NSSearchField()
        search.placeholderString = "搜索版本"
        search.stringValue = store.remoteQuery
        search.target = self
        search.action = #selector(searchRemote(_:))
        search.translatesAutoresizingMaskIntoConstraints = false
        search.widthAnchor.constraint(equalToConstant: 150).isActive = true
        listHead.addArrangedSubview(search)
        listBox.addArrangedSubview(listHead)
        if store.remoteVersions.isEmpty {
            listBox.addArrangedSubview(label(store.remoteLoading ? "正在读取版本清单…" : "还没有读取清单。", size: 10.5, color: store.dimColor))
            store.loadRemote()
        } else {
            for (idx, v) in store.filteredRemote.enumerated() {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 8
                row.addArrangedSubview(label(v.id, size: 11, color: store.textColor))
                row.addArrangedSubview(label(v.kind, size: 9, color: store.dimColor))
                let spacer = NSView()
                spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
                row.addArrangedSubview(spacer)
                if store.boot?.installed.contains(where: { $0.id == v.id }) == true {
                    row.addArrangedSubview(label("已安装", size: 9.5, color: store.dimColor))
                    let again = NSButton(title: "重装", target: self, action: #selector(reinstallRemote(_:)))
                    again.bezelStyle = .rounded
                    again.tag = idx
                    again.isEnabled = store.installTask == nil
                    row.addArrangedSubview(again)
                    let del = NSButton(title: "删除", target: self, action: #selector(deleteRemote(_:)))
                    del.bezelStyle = .rounded
                    del.tag = idx
                    del.isEnabled = store.installTask == nil
                    row.addArrangedSubview(del)
                } else {
                    let b = NSButton(title: "安装", target: self, action: #selector(installRemote(_:)))
                    b.bezelStyle = .rounded
                    b.tag = idx
                    b.isEnabled = store.installTask == nil
                    row.addArrangedSubview(b)
                }
                addFull(row, to: listBox)
            }
        }
        if store.filteredRemote.count < store.remoteVersions.count {
            let more = NSButton(title: "显示更多", target: self, action: #selector(loadMoreRemote))
            more.bezelStyle = .rounded
            listBox.addArrangedSubview(more)
        }
        addFull(card(listBox), to: stack)
        return stack
    }

    @objc private func loadMoreRemote() { store.remoteLimit += 80; store.changed() }

    @objc private func searchRemote(_ sender: NSSearchField) { store.remoteQuery = sender.stringValue; store.changed() }

    @objc private func loaderGameChanged(_ sender: NSPopUpButton) {
        store.loaderGame = sender.titleOfSelectedItem ?? ""
        store.loaderVersions = []; store.loaderVersion = ""
    }

    @objc private func loaderKindChanged(_ sender: NSPopUpButton) {
        store.loaderKind = sender.titleOfSelectedItem ?? "fabric"
        store.loaderVersions = []; store.loaderVersion = ""
    }

    @objc private func loaderVersionChanged(_ sender: NSPopUpButton) { store.loaderVersion = sender.titleOfSelectedItem ?? "" }
    @objc private func queryLoaders() { store.loadLoaderVersions() }
    @objc private func installLoaderAction() { store.installLoader() }
    @objc private func removeJavaAction(_ sender: NSButton) { store.removeJava(sender.tag) }

    @objc private func reinstallRemote(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < store.filteredRemote.count else { return }
        store.install(store.filteredRemote[sender.tag].id)
    }

    @objc private func deleteRemote(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < store.filteredRemote.count else { return }
        store.deleteVersion(store.filteredRemote[sender.tag].id)
    }

    @objc private func loadRemote() { store.loadRemote() }

    @objc private func cancelInstall() { store.cancelInstall() }

    @objc private func installRemote(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < store.filteredRemote.count else { return }
        store.install(store.filteredRemote[sender.tag].id)
    }

    @objc private func installJava(_ sender: NSButton) {
        store.installJava(sender.tag)
    }

    private func modsPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        let title = NSStackView()
        title.orientation = .vertical
        title.spacing = 2
        title.addArrangedSubview(label("模组", size: 18, weight: .semibold, color: store.textColor))
        title.addArrangedSubview(label(store.selectedVersion.isEmpty ? "先选择版本" : store.selectedVersion, size: 10, color: store.dimColor))
        head.addArrangedSubview(title)
        let refresh = NSButton(title: "刷新", target: self, action: #selector(refreshMods))
        refresh.bezelStyle = .rounded
        head.addArrangedSubview(refresh)
        addFull(card(head), to: stack)

        let searchBox = NSStackView()
        searchBox.orientation = .vertical
        searchBox.alignment = .leading
        searchBox.spacing = 4
        searchBox.addArrangedSubview(label("Modrinth 搜索", size: 12, weight: .semibold, color: store.textColor))
        let srow = NSStackView()
        srow.orientation = .horizontal
        srow.spacing = 6
        let q = NSTextField(string: store.mrQuery)
        q.placeholderString = "搜索模组"
        q.target = self; q.action = #selector(runModSearch(_:))
        q.translatesAutoresizingMaskIntoConstraints = false
        q.widthAnchor.constraint(equalToConstant: 180).isActive = true
        srow.addArrangedSubview(q)
        let g = NSTextField(string: store.mrGame)
        g.placeholderString = "游戏版本"
        g.target = self; g.action = #selector(modGameChanged(_:))
        g.translatesAutoresizingMaskIntoConstraints = false
        g.widthAnchor.constraint(equalToConstant: 90).isActive = true
        srow.addArrangedSubview(g)
        let lp = NSPopUpButton()
        let loaders = ["fabric", "quilt", "neoforge", "forge"]
        for l in loaders { lp.addItem(withTitle: l) }
        if let i = loaders.firstIndex(of: store.mrLoader) { lp.selectItem(at: i) }
        lp.target = self; lp.action = #selector(modLoaderChanged(_:))
        srow.addArrangedSubview(lp)
        let sb = NSButton(title: store.mrLoading ? "搜索中…" : "搜索", target: self, action: #selector(runModSearch(_:)))
        sb.bezelStyle = .rounded
        srow.addArrangedSubview(sb)
        searchBox.addArrangedSubview(srow)
        if !store.mrHits.isEmpty {
            searchBox.addArrangedSubview(label("找到 \(store.mrTotal) 个结果", size: 9.5, color: store.dimColor))
            for hit in store.mrHits.prefix(6) {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 6
                row.addArrangedSubview(label(hit.title, size: 10.5, color: store.textColor))
                let sp = NSView(); sp.setContentHuggingPriority(.defaultLow, for: .horizontal); row.addArrangedSubview(sp)
                let ib = NSButton(title: "安装", target: self, action: #selector(installSearchHit(_:)))
                ib.bezelStyle = .rounded
                ib.tag = store.mrHits.firstIndex(where: { $0.projectId == hit.projectId }) ?? 0
                ib.isEnabled = store.installTask == nil && !store.selectedVersion.isEmpty
                row.addArrangedSubview(ib)
                addFull(row, to: searchBox)
            }
        }
        addFull(card(searchBox), to: stack)

        let list = NSStackView()
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 4
        if store.mods.isEmpty {
            list.addArrangedSubview(label("没有模组，或还没读取。", size: 10.5, color: store.dimColor))
        } else {
            for (i, mod) in store.mods.enumerated() {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 8
                let toggle = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleModAction(_:)))
                toggle.state = mod.enabled ? .on : .off
                toggle.tag = i
                row.addArrangedSubview(toggle)
                let info = NSStackView()
                info.orientation = .vertical
                info.spacing = 1
                info.addArrangedSubview(label(mod.name.isEmpty ? mod.fileName : mod.name, size: 11, color: store.textColor))
                info.addArrangedSubview(label("\(mod.fileName) · \(mod.version)", size: 9, color: store.dimColor))
                row.addArrangedSubview(info)
                let spacer = NSView()
                spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
                row.addArrangedSubview(spacer)
                let del = NSButton(title: "删除", target: self, action: #selector(deleteModAction(_:)))
                del.bezelStyle = .rounded
                del.tag = i
                row.addArrangedSubview(del)
                addFull(row, to: list)
            }
        }
        addFull(card(list), to: stack)
        if store.modsVersion != store.selectedVersion { store.loadMods() }
        return stack
    }

    @objc private func refreshMods() { store.loadMods() }
    @objc private func runModSearch(_ sender: Any?) { store.searchMods() }
    @objc private func modGameChanged(_ sender: NSTextField) { store.mrGame = sender.stringValue }
    @objc private func modLoaderChanged(_ sender: NSPopUpButton) { store.mrLoader = sender.titleOfSelectedItem ?? "fabric" }
    @objc private func installSearchHit(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < store.mrHits.count else { return }
        store.installMod(store.mrHits[sender.tag])
    }
    @objc private func toggleModAction(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < store.mods.count else { return }
        store.toggleMod(store.mods[sender.tag], enabled: sender.state == .on)
    }
    @objc private func deleteModAction(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < store.mods.count else { return }
        store.deleteMod(store.mods[sender.tag])
    }

    private func savesPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        let title = NSStackView()
        title.orientation = .vertical
        title.spacing = 2
        title.addArrangedSubview(label("存档", size: 18, weight: .semibold, color: store.textColor))
        title.addArrangedSubview(label(store.selectedVersion.isEmpty ? "先选择版本" : store.selectedVersion, size: 10, color: store.dimColor))
        head.addArrangedSubview(title)
        let refresh = NSButton(title: "刷新", target: self, action: #selector(refreshSaves))
        refresh.bezelStyle = .rounded
        head.addArrangedSubview(refresh)
        addFull(card(head), to: stack)

        let worlds = NSStackView()
        worlds.orientation = .vertical
        worlds.alignment = .leading
        worlds.spacing = 4
        worlds.addArrangedSubview(label("世界", size: 12, weight: .semibold, color: store.textColor))
        if store.saves.isEmpty {
            worlds.addArrangedSubview(label("没有存档，或还没读取。", size: 10.5, color: store.dimColor))
        } else {
            for w in store.saves {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 8
                let info = NSStackView()
                info.orientation = .vertical
                info.spacing = 1
                info.addArrangedSubview(label(w.name, size: 11, color: store.textColor))
                info.addArrangedSubview(label(String(format: "%.1f 小时 · %llu MB", w.playHours, w.sizeBytes / 1024 / 1024), size: 9, color: store.dimColor))
                row.addArrangedSubview(info)
                let sp = NSView(); sp.setContentHuggingPriority(.defaultLow, for: .horizontal); row.addArrangedSubview(sp)
                let b = NSButton(title: "备份", target: self, action: #selector(backupWorldAction(_:)))
                b.bezelStyle = .rounded
                b.isEnabled = !store.busy
                b.toolTip = w.id
                row.addArrangedSubview(b)
                addFull(row, to: worlds)
            }
        }
        addFull(card(worlds), to: stack)

        let backups = NSStackView()
        backups.orientation = .vertical
        backups.alignment = .leading
        backups.spacing = 4
        backups.addArrangedSubview(label("备份", size: 12, weight: .semibold, color: store.textColor))
        if store.backups.isEmpty {
            backups.addArrangedSubview(label("还没有备份。", size: 10.5, color: store.dimColor))
        } else {
            for b in store.backups {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 8
                let info = NSStackView()
                info.orientation = .vertical
                info.spacing = 1
                info.addArrangedSubview(label(b.label.isEmpty ? b.world : b.label, size: 11, color: store.textColor))
                info.addArrangedSubview(label(Date(timeIntervalSince1970: TimeInterval(b.created)).formatted(date: .abbreviated, time: .shortened), size: 9, color: store.dimColor))
                row.addArrangedSubview(info)
                let sp = NSView(); sp.setContentHuggingPriority(.defaultLow, for: .horizontal); row.addArrangedSubview(sp)
                let rb = NSButton(title: "还原", target: self, action: #selector(restoreBackupAction(_:)))
                rb.bezelStyle = .rounded
                rb.isEnabled = !store.busy
                rb.toolTip = b.id
                row.addArrangedSubview(rb)
                let db = NSButton(title: "删除", target: self, action: #selector(deleteBackupAction(_:)))
                db.bezelStyle = .rounded
                db.toolTip = b.id
                row.addArrangedSubview(db)
                addFull(row, to: backups)
            }
        }
        addFull(card(backups), to: stack)
        if store.savesVersion != store.selectedVersion { store.loadSaves() }
        return stack
    }

    @objc private func refreshSaves() { store.loadSaves() }
    @objc private func backupWorldAction(_ sender: NSButton) {
        guard let id = sender.toolTip, let w = store.saves.first(where: { $0.id == id }) else { return }
        store.backupWorld(w)
    }
    @objc private func restoreBackupAction(_ sender: NSButton) {
        guard let id = sender.toolTip, let b = store.backups.first(where: { $0.id == id }) else { return }
        store.restoreBackup(b)
    }
    @objc private func deleteBackupAction(_ sender: NSButton) {
        guard let id = sender.toolTip, let b = store.backups.first(where: { $0.id == id }) else { return }
        store.deleteBackup(b)
    }

    private func packsPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        let head = NSStackView()
        head.orientation = .vertical
        head.spacing = 2
        head.addArrangedSubview(label("整合包", size: 18, weight: .semibold, color: store.textColor))
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 6
        let path = NSTextField(string: store.packPath)
        path.placeholderString = "粘贴 .mrpack 路径"
        path.translatesAutoresizingMaskIntoConstraints = false
        path.widthAnchor.constraint(equalToConstant: 360).isActive = true
        row.addArrangedSubview(path)
        let inspect = NSButton(title: "检查", target: self, action: #selector(inspectPackAction(_:)))
        inspect.bezelStyle = .rounded
        row.addArrangedSubview(inspect)
        let imp = NSButton(title: "导入", target: self, action: #selector(importPackAction))
        imp.bezelStyle = .rounded
        imp.isEnabled = store.installTask == nil
        row.addArrangedSubview(imp)
        head.addArrangedSubview(row)
        if let p = store.packInfo {
            head.addArrangedSubview(label("\(p.name) · MC \(p.dependencies["minecraft"] ?? "?")", size: 10, color: store.dimColor))
        }
        let exp = NSButton(title: "导出当前版本", target: self, action: #selector(exportPackAction))
        exp.bezelStyle = .rounded
        exp.isEnabled = !store.selectedVersion.isEmpty
        head.addArrangedSubview(exp)
        addFull(card(head), to: stack)

        let list = NSStackView()
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 4
        list.addArrangedSubview(label("已导入", size: 12, weight: .semibold, color: store.textColor))
        if store.packs.isEmpty {
            list.addArrangedSubview(label("还没有导入整合包。", size: 10.5, color: store.dimColor))
        } else {
            for p in store.packs {
                list.addArrangedSubview(label("\(p.name) · \(p.gameVersion) · \(p.loader) \(p.loaderVersion) · \(p.modCount) 个文件", size: 10, color: store.textColor))
            }
        }
        addFull(card(list), to: stack)
        if !store.packsLoaded { store.loadPacks() }
        return stack
    }

    @objc private func inspectPackAction(_ sender: NSTextField) {
        store.packPath = sender.stringValue
        store.inspectPack()
    }
    @objc private func importPackAction() { store.importPack() }
    @objc private func exportPackAction() { store.exportPack() }

    private func onlinePage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        head.addArrangedSubview(label("联机", size: 18, weight: .semibold, color: store.textColor))
        if let tc = store.tc {
            head.addArrangedSubview(label(tc.ready ? "已就绪" : (tc.preparing ? "准备中" : "未启动"), size: 10, color: store.dimColor))
        }
        let refresh = NSButton(title: "刷新", target: self, action: #selector(refreshOnline))
        refresh.bezelStyle = .rounded
        head.addArrangedSubview(refresh)
        addFull(card(head), to: stack)

        let body = NSStackView()
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = 6
        if let tc = store.tc {
            body.addArrangedSubview(label("Terracotta \(tc.version)" + (tc.port.map { " · 端口 \($0)" } ?? ""), size: 11, color: store.textColor))
            if let e = tc.error, !e.isEmpty { body.addArrangedSubview(label(e, size: 10, color: .systemRed)) }
            if tc.preparing { body.addArrangedSubview(label(tc.prepareText, size: 10, color: store.dimColor)) }
        }
        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.spacing = 6
        let start = NSButton(title: store.tcBusy ? "处理中…" : "启动/刷新隧道", target: self, action: #selector(refreshOnline))
        start.bezelStyle = .rounded
        start.isEnabled = !store.tcBusy
        actions.addArrangedSubview(start)
        let create = NSButton(title: "创建房间", target: self, action: #selector(createRoom))
        create.bezelStyle = .rounded
        create.isEnabled = !store.tcBusy && store.tc?.ready == true
        actions.addArrangedSubview(create)
        let leave = NSButton(title: "退出", target: self, action: #selector(leaveRoom))
        leave.bezelStyle = .rounded
        leave.isEnabled = !store.tcBusy
        actions.addArrangedSubview(leave)
        body.addArrangedSubview(actions)
        let jrow = NSStackView()
        jrow.orientation = .horizontal
        jrow.spacing = 6
        let room = NSTextField(string: store.tcRoom)
        room.placeholderString = "房间码"
        room.translatesAutoresizingMaskIntoConstraints = false
        room.widthAnchor.constraint(equalToConstant: 160).isActive = true
        room.target = self; room.action = #selector(joinRoom(_:))
        jrow.addArrangedSubview(room)
        let join = NSButton(title: "加入房间", target: self, action: #selector(joinRoomAction))
        join.bezelStyle = .rounded
        join.isEnabled = !store.tcBusy && store.tc?.ready == true
        jrow.addArrangedSubview(join)
        body.addArrangedSubview(jrow)
        addFull(card(body), to: stack)
        if !store.onlineLoaded { store.loadOnline() }
        return stack
    }

    private func serversPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        head.addArrangedSubview(label("服务器", size: 18, weight: .semibold, color: store.textColor))
        let ping = NSButton(title: "全部 Ping", target: self, action: #selector(pingServersAction))
        ping.bezelStyle = .rounded
        head.addArrangedSubview(ping)
        addFull(card(head), to: stack)

        let list = NSStackView()
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 4
        if store.servers.isEmpty {
            list.addArrangedSubview(label("还没有收藏服务器。", size: 10.5, color: store.dimColor))
        } else {
            for srv in store.servers {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 8
                let info = NSStackView()
                info.orientation = .vertical
                info.spacing = 1
                info.addArrangedSubview(label(srv.name.isEmpty ? srv.address : srv.name, size: 11, color: store.textColor))
                let ms = srv.lastPingMs.map { " · \($0) ms" } ?? ""
                let pl = srv.playersOnline.map { " · \($0) 人" } ?? ""
                info.addArrangedSubview(label("\(srv.address):\(srv.port)\(ms)\(pl)", size: 9, color: store.dimColor))
                row.addArrangedSubview(info)
                let sp = NSView(); sp.setContentHuggingPriority(.defaultLow, for: .horizontal); row.addArrangedSubview(sp)
                let del = NSButton(title: "删除", target: self, action: #selector(removeServerAction(_:)))
                del.bezelStyle = .rounded
                del.toolTip = srv.id
                row.addArrangedSubview(del)
                addFull(row, to: list)
            }
        }
        addFull(card(list), to: stack)
        if !store.serversLoaded { store.loadServers() }
        return stack
    }

    private func diagnosticsPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        head.addArrangedSubview(label("诊断", size: 18, weight: .semibold, color: store.textColor))
        let scan = NSButton(title: "重新扫描", target: self, action: #selector(refreshDiagnostics))
        scan.bezelStyle = .rounded
        head.addArrangedSubview(scan)
        let export = NSButton(title: "导出日志", target: self, action: #selector(exportLogsAction))
        export.bezelStyle = .rounded
        head.addArrangedSubview(export)
        addFull(card(head), to: stack)

        if let c = store.crash, !c.title.isEmpty {
            let crash = NSStackView()
            crash.orientation = .vertical
            crash.alignment = .leading
            crash.spacing = 3
            crash.addArrangedSubview(label(c.title, size: 12, weight: .semibold, color: store.textColor))
            crash.addArrangedSubview(label(c.reason, size: 10, color: store.dimColor))
            for s in c.suggestions { crash.addArrangedSubview(label("· \(s)", size: 10, color: store.dimColor)) }
            if !c.excerpt.isEmpty { crash.addArrangedSubview(label(c.excerpt, size: 9, color: store.dimColor)) }
            addFull(card(crash), to: stack)
        }

        let cleanup = NSStackView()
        cleanup.orientation = .vertical
        cleanup.alignment = .leading
        cleanup.spacing = 3
        cleanup.addArrangedSubview(label("可清理项", size: 12, weight: .semibold, color: store.textColor))
        if store.cleanup.isEmpty { cleanup.addArrangedSubview(label("没有可清理项。", size: 10, color: store.dimColor)) }
        for item in store.cleanup {
            cleanup.addArrangedSubview(label("\(item.description) · \(item.size / 1024 / 1024) MB", size: 10, color: store.dimColor))
        }
        addFull(card(cleanup), to: stack)
        if !store.diagLoaded { store.loadDiagnostics() }
        return stack
    }

    @objc private func refreshOnline() { store.tcRefresh() }
    @objc private func createRoom() { store.tcCreateRoom() }
    @objc private func leaveRoom() { store.tcLeave() }
    @objc private func joinRoom(_ sender: NSTextField) { store.tcRoom = sender.stringValue; store.tcJoinRoom(sender.stringValue) }
    @objc private func joinRoomAction() { store.tcJoinRoom(store.tcRoom) }
    @objc private func pingServersAction() { store.pingServers() }
    @objc private func removeServerAction(_ sender: NSButton) {
        guard let id = sender.toolTip else { return }
        store.removeServer(id)
    }
    @objc private func refreshDiagnostics() { store.loadDiagnostics() }
    @objc private func exportLogsAction() { store.exportLogs() }

    private func frpPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        head.addArrangedSubview(label("FRP 穿透", size: 18, weight: .semibold, color: store.textColor))
        head.addArrangedSubview(label(store.frpStatus?.running == true ? "运行中" : "未运行", size: 10, color: store.dimColor))
        addFull(card(head), to: stack)
        let cfg = NSStackView()
        cfg.orientation = .vertical
        cfg.alignment = .leading
        cfg.spacing = 5
        let addr = NSTextField(string: store.frpConfig.serverAddr)
        addr.placeholderString = "服务器地址"
        addr.translatesAutoresizingMaskIntoConstraints = false
        addr.widthAnchor.constraint(equalToConstant: 260).isActive = true
        addr.target = self; addr.action = #selector(frpAddrChanged(_:))
        cfg.addArrangedSubview(addr)
        let token = NSTextField(string: store.frpConfig.token)
        token.placeholderString = "Token"
        token.translatesAutoresizingMaskIntoConstraints = false
        token.widthAnchor.constraint(equalToConstant: 260).isActive = true
        token.target = self; token.action = #selector(frpTokenChanged(_:))
        cfg.addArrangedSubview(token)
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 6
        let save = NSButton(title: "保存", target: self, action: #selector(saveFrpAction(_:)))
        save.bezelStyle = .rounded
        row.addArrangedSubview(save)
        let start = NSButton(title: "启动", target: self, action: #selector(startFrpAction))
        start.bezelStyle = .rounded
        row.addArrangedSubview(start)
        let stop = NSButton(title: "停止", target: self, action: #selector(stopFrpAction))
        stop.bezelStyle = .rounded
        row.addArrangedSubview(stop)
        cfg.addArrangedSubview(row)
        addFull(card(cfg), to: stack)
        if !store.extraLoaded { store.loadExtras() }
        return stack
    }

    private func tunePage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.addArrangedSubview(label("调优", size: 18, weight: .semibold, color: store.textColor))
        if let m = store.memRec {
            stack.addArrangedSubview(label("推荐内存 \(m.recommendedGb) GB · \(m.reason)", size: 10, color: store.dimColor))
        }
        let low = NSButton(checkboxWithTitle: "低内存模式", target: self, action: #selector(tweakToggle(_:)))
        low.state = store.tweaks?.lowMemory == true ? .on : .off
        low.tag = 0
        stack.addArrangedSubview(low)
        let gc = NSButton(checkboxWithTitle: "智能 GC", target: self, action: #selector(tweakToggle(_:)))
        gc.state = store.tweaks?.smartGc == true ? .on : .off
        gc.tag = 1
        stack.addArrangedSubview(gc)
        let touch = NSButton(checkboxWithTitle: "触控模式", target: self, action: #selector(tweakToggle(_:)))
        touch.state = store.tweaks?.touchMode == true ? .on : .off
        touch.tag = 2
        stack.addArrangedSubview(touch)
        if !store.extraLoaded { store.loadExtras() }
        return stack
    }

    private func communityPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        head.addArrangedSubview(label("社区分享", size: 18, weight: .semibold, color: store.textColor))
        let copy = NSButton(title: "复制分享文案", target: self, action: #selector(copyShareAction))
        copy.bezelStyle = .rounded
        head.addArrangedSubview(copy)
        addFull(card(head), to: stack)
        let text = NSTextView()
        text.string = store.shareText.isEmpty ? "选择版本后生成分享文案。" : store.shareText
        text.isEditable = false
        text.drawsBackground = false
        text.textColor = store.textColor
        text.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        let scroll = NSScrollView()
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 220).isActive = true
        addFull(card(scroll), to: stack)
        if !store.extraLoaded { store.loadExtras() }
        return stack
    }

    private func updatePage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        let head = NSStackView()
        head.orientation = .horizontal
        head.spacing = 8
        head.addArrangedSubview(label("更新", size: 18, weight: .semibold, color: store.textColor))
        let check = NSButton(title: "检查更新", target: self, action: #selector(checkUpdateAction))
        check.bezelStyle = .rounded
        head.addArrangedSubview(check)
        addFull(card(head), to: stack)
        if let u = store.updateInfo {
            stack.addArrangedSubview(label("当前 \(u.current) → 最新 \(u.latest)", size: 11, color: store.textColor))
            stack.addArrangedSubview(label(u.hasUpdate ? "发现新版本 \(u.assetName)" : "已是最新版本", size: 10, color: store.dimColor))
        } else {
            stack.addArrangedSubview(label("尚未检查。", size: 10, color: store.dimColor))
        }
        if !store.extraLoaded { store.loadExtras() }
        return stack
    }

    private func tasksPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.addArrangedSubview(label("任务", size: 18, weight: .semibold, color: store.textColor))
        if store.tasks.isEmpty {
            stack.addArrangedSubview(label("没有任务记录。", size: 10, color: store.dimColor))
        } else {
            for t in store.tasks {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 8
                row.addArrangedSubview(label(t.label.isEmpty ? t.method : t.label, size: 10, color: store.textColor))
                row.addArrangedSubview(label("\(t.status) · \(Int(t.frac * 100))%", size: 9, color: store.dimColor))
                if t.status == "running" {
                    let cancel = NSButton(title: "取消", target: self, action: #selector(cancelTaskAction(_:)))
                    cancel.bezelStyle = .rounded
                    cancel.toolTip = t.taskId
                    row.addArrangedSubview(cancel)
                }
                stack.addArrangedSubview(row)
            }
        }
        if !store.extraLoaded { store.loadExtras() }
        return stack
    }

    private func aboutPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 5
        stack.addArrangedSubview(label("GlassMC", size: 22, weight: .bold, color: store.textColor))
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.5.0"
        stack.addArrangedSubview(label("版本 \(version)", size: 10, color: store.dimColor))
        stack.addArrangedSubview(label("macOS 原生液态玻璃 Minecraft 启动器", size: 10, color: store.dimColor))
        stack.addArrangedSubview(label("共享 Rust 核心 · SwiftUI / AppKit / WinUI 3 / GTK4", size: 9, color: store.dimColor))
        return stack
    }

    @objc private func frpAddrChanged(_ sender: NSTextField) { store.frpConfig.serverAddr = sender.stringValue }
    @objc private func frpTokenChanged(_ sender: NSTextField) { store.frpConfig.token = sender.stringValue }
    @objc private func saveFrpAction(_ sender: NSButton) { store.saveFrp() }
    @objc private func startFrpAction() { store.frpStart() }
    @objc private func stopFrpAction() { store.frpStop() }
    @objc private func tweakToggle(_ sender: NSButton) {
        let keys = ["lowMemory", "smartGc", "touchMode"]
        guard sender.tag >= 0, sender.tag < keys.count else { return }
        store.setTweak(keys[sender.tag], sender.state == .on)
    }
    @objc private func copyShareAction() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(store.shareText, forType: .string)
        store.status = "已复制到剪贴板"
    }
    @objc private func checkUpdateAction() { store.checkUpdate() }
    @objc private func cancelTaskAction(_ sender: NSButton) {
        guard let id = sender.toolTip else { return }
        store.cancelTask(id)
    }

    private func accountsPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        let addRow = NSStackView()
        addRow.orientation = .horizontal
        addRow.spacing = 8
        let field = NSTextField(string: store.offlineName)
        field.placeholderString = "玩家名"
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 200).isActive = true
        field.target = self
        field.action = #selector(offlineNameChanged(_:))
        addRow.addArrangedSubview(field)
        let add = NSButton(title: "添加离线账号", target: self, action: #selector(addOffline))
        add.bezelStyle = .rounded
        addRow.addArrangedSubview(add)
        addFull(card(addRow), to: stack)

        for account in store.boot?.accounts ?? [] {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10
            row.addArrangedSubview(label(account.username, size: 13, weight: .medium, color: store.textColor))
            row.addArrangedSubview(label(account.type == "offline" ? "离线" : account.type, size: 10.5, color: store.dimColor))
            row.addArrangedSubview(NSView())
            if store.boot?.activeAccount?.id == account.id {
                row.addArrangedSubview(label("当前", size: 10, weight: .medium, color: store.accent))
            } else {
                let b = NSButton(title: "切换", target: self, action: #selector(switchAccount(_:)))
                b.bezelStyle = .rounded
                b.identifier = NSUserInterfaceItemIdentifier(account.id)
                row.addArrangedSubview(b)
            }
            addFull(card(row), to: stack)
        }
        return stack
    }

    private func settingsPage() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        let info = NSStackView()
        info.orientation = .vertical
        info.alignment = .leading
        info.spacing = 5
        info.addArrangedSubview(label("运行环境", size: 12.5, weight: .semibold, color: store.textColor))
        info.addArrangedSubview(label("平台：\(store.boot?.platform ?? "—") · \(store.boot?.arch ?? "")", size: 11.5, color: store.dimColor))
        info.addArrangedSubview(label("数据目录：\(store.boot?.dataRoot ?? "—")", size: 10.5, color: store.dimColor, mono: true))
        info.addArrangedSubview(label("游戏目录：\(store.boot?.gameDir ?? "—")", size: 10.5, color: store.dimColor, mono: true))
        addFull(card(info), to: stack)

        let mem = NSStackView()
        mem.orientation = .vertical
        mem.alignment = .leading
        mem.spacing = 6
        mem.addArrangedSubview(label("内存：\(Int(store.memoryGB)) GB", size: 12.5, weight: .semibold, color: store.textColor))
        let slider = NSSlider(value: store.memoryGB, minValue: 1, maxValue: 32, target: self, action: #selector(memoryChanged(_:)))
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 360).isActive = true
        mem.addArrangedSubview(slider)
        addFull(card(mem), to: stack)

        let java = NSStackView()
        java.orientation = .vertical
        java.alignment = .leading
        java.spacing = 4
        java.addArrangedSubview(label("Java 运行时", size: 12.5, weight: .semibold, color: store.textColor))
        for j in store.boot?.java ?? [] {
            java.addArrangedSubview(label("Java \(j.version) · \(j.vendor) · \(j.arch)", size: 10.5, color: store.dimColor))
        }
        if (store.boot?.java ?? []).isEmpty { java.addArrangedSubview(label("未检测到 Java", size: 11, color: store.dimColor)) }
        addFull(card(java), to: stack)
        return stack
    }

    private func themePage() -> NSView {
        ThemeEditorView(store: store)
    }

    @objc private func launchGame() { store.launch() }
    @objc private func chooseVersion(_ sender: NSButton) {
        guard let versions = store.boot?.installed, sender.tag < versions.count else { return }
        store.selectVersion(versions[sender.tag].id)
    }
    @objc private func switchAccount(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue, let a = store.boot?.accounts.first(where: { $0.id == id }) else { return }
        store.setActive(a)
    }
    @objc private func addOffline() { store.addOffline() }
    @objc private func offlineNameChanged(_ sender: NSTextField) { store.offlineName = sender.stringValue }
    @objc private func memoryChanged(_ sender: NSSlider) { store.memoryGB = sender.doubleValue; store.saveMemory() }
    @objc private func themeClicked(_ sender: NSButton) {
        guard sender.tag < ThemePresets.all.count else { return }
        store.applyTheme(ThemePresets.all[sender.tag])
    }
}
