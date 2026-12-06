import AppKit

extension NSColor {
    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? NSColor.white
        return String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}

final class ThemeEditorView: NSView {
    private let store: AppKitStore
    private var jsonView: NSTextView!
    private let colors: [(String, String)] = [
        ("accent", "主强调色"), ("accent2", "次强调色"), ("accentHi", "高亮"),
        ("shell", "窗口底色"), ("sidebar", "侧栏底色"), ("card", "卡片颜色"),
        ("text", "主文字"), ("textDim", "次文字"), ("textDimmer", "弱文字"), ("border", "描边")
    ]

    init(store: AppKitStore) {
        self.store = store
        super.init(frame: .zero)
        build()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func title(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: 12.5, weight: .semibold)
        l.textColor = store.textColor
        return l
    }

    private func desc(_ text: String) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.font = .systemFont(ofSize: 10.5)
        l.textColor = store.dimColor
        l.maximumNumberOfLines = 0
        return l
    }

    private func card(_ content: NSView) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.cornerRadius = 12
        v.layer?.cornerCurve = .continuous
        v.layer?.backgroundColor = store.cardColor.cgColor
        v.layer?.borderColor = store.borderColor.cgColor
        v.layer?.borderWidth = 1
        content.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: v.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -12),
        ])
        return v
    }

    private func build() {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
            root.topAnchor.constraint(equalTo: topAnchor),
            root.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        let head = NSStackView()
        head.orientation = .vertical
        head.alignment = .leading
        head.spacing = 4
        head.addArrangedSubview(title("外观工作室"))
        head.addArrangedSubview(desc("颜色、透明度、圆角与布局实时预览；保存后写入共享 theme.json。原生端不使用 CSS/元素选择器。"))
        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.spacing = 8
        let save = NSButton(title: "保存主题", target: self, action: #selector(saveTheme))
        save.bezelStyle = .rounded
        let reset = NSButton(title: "恢复默认", target: self, action: #selector(resetTheme))
        reset.bezelStyle = .rounded
        actions.addArrangedSubview(save)
        actions.addArrangedSubview(reset)
        head.addArrangedSubview(actions)
        addFull(card(head), to: root)

        // 预设
        let presets = NSStackView()
        presets.orientation = .vertical
        presets.alignment = .leading
        presets.spacing = 7
        presets.addArrangedSubview(title("预设"))
        var rows = NSStackView()
        rows.orientation = .horizontal
        rows.spacing = 7
        var col = 0
        for p in ThemePresets.all {
            let b = NSButton(title: p.name, target: self, action: #selector(presetClicked(_:)))
            b.tag = ThemePresets.all.firstIndex(where: { $0.id == p.id }) ?? 0
            b.bezelStyle = .rounded
            b.contentTintColor = store.activeTheme.id == p.id ? store.accent : store.textColor
            rows.addArrangedSubview(b)
            col += 1
            if col % 3 == 0 { presets.addArrangedSubview(rows); rows = NSStackView(); rows.orientation = .horizontal; rows.spacing = 7; col = 0 }
        }
        if col > 0 { presets.addArrangedSubview(rows) }
        addFull(card(presets), to: root)

        // 颜色
        let colorBox = NSStackView()
        colorBox.orientation = .vertical
        colorBox.alignment = .leading
        colorBox.spacing = 6
        colorBox.addArrangedSubview(title("颜色"))
        for (key, label) in colors {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 8
            let name = NSTextField(labelWithString: label)
            name.font = .systemFont(ofSize: 10.5)
            name.textColor = store.dimColor
            name.widthAnchor.constraint(equalToConstant: 72).isActive = true
            row.addArrangedSubview(name)
            let well = NSColorWell()
            well.color = NSColor(hex: colorHex(key))
            well.identifier = NSUserInterfaceItemIdentifier(key)
            well.target = self
            well.action = #selector(colorChanged(_:))
            well.translatesAutoresizingMaskIntoConstraints = false
            well.widthAnchor.constraint(equalToConstant: 34).isActive = true
            well.heightAnchor.constraint(equalToConstant: 22).isActive = true
            row.addArrangedSubview(well)
            let hex = NSTextField(labelWithString: colorHex(key))
            hex.font = .monospacedSystemFont(ofSize: 9, weight: .regular)
            hex.textColor = store.dimTextColor
            row.addArrangedSubview(hex)
            colorBox.addArrangedSubview(row)
        }
        addFull(card(colorBox), to: root)

        // 数值
        let sliders = NSStackView()
        sliders.orientation = .vertical
        sliders.alignment = .leading
        sliders.spacing = 7
        sliders.addArrangedSubview(title("透明度与尺寸"))
        addSlider("窗口不透明度", key: "alpha.shell", min: 0, max: 1, value: store.activeTheme.alpha?.shell ?? 0.84, to: sliders)
        addSlider("侧栏不透明度", key: "alpha.sidebar", min: 0, max: 1, value: store.activeTheme.alpha?.sidebar ?? 0.52, to: sliders)
        addSlider("卡片不透明度", key: "alpha.card", min: 0, max: 0.5, value: store.activeTheme.alpha?.card ?? 0.062, to: sliders)
        addSlider("玻璃系数", key: "alpha.glass", min: 0, max: 1, value: store.activeTheme.alpha?.glass ?? 1, to: sliders)
        addSlider("侧栏宽度", key: "layout.sidebarWidth", min: 56, max: 360, value: store.activeTheme.layout?.sidebarWidth ?? 208, to: sliders)
        addSlider("大圆角", key: "radius.lg", min: 0, max: 40, value: store.activeTheme.radius?.lg ?? 14, to: sliders)
        addFull(card(sliders), to: root)

        // JSON
        let js = NSStackView()
        js.orientation = .vertical
        js.alignment = .leading
        js.spacing = 7
        let jh = NSStackView()
        jh.orientation = .horizontal
        jh.spacing = 8
        jh.addArrangedSubview(title("完整 JSON"))
        let export = NSButton(title: "导出", target: self, action: #selector(exportJSON))
        export.bezelStyle = .rounded
        let imp = NSButton(title: "导入", target: self, action: #selector(importJSON))
        imp.bezelStyle = .rounded
        jh.addArrangedSubview(export); jh.addArrangedSubview(imp)
        js.addArrangedSubview(jh)
        jsonView = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 160))
        jsonView.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        jsonView.isEditable = true
        jsonView.isVerticallyResizable = true
        jsonView.isHorizontallyResizable = false
        jsonView.autoresizingMask = [.width]
        jsonView.textContainer?.widthTracksTextView = true
        jsonView.textColor = store.textColor
        jsonView.drawsBackground = false
        let scroll = NSScrollView()
        scroll.documentView = jsonView
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 160).isActive = true
        scroll.widthAnchor.constraint(greaterThanOrEqualToConstant: 400).isActive = true
        js.addArrangedSubview(scroll)
        addFull(card(js), to: root)
    }

    private func addFull(_ view: NSView, to stack: NSStackView) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func addSlider(_ label: String, key: String, min: Double, max: Double, value: Double, to stack: NSStackView) {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        let name = NSTextField(labelWithString: label)
        name.font = .systemFont(ofSize: 10.5)
        name.textColor = store.dimColor
        name.widthAnchor.constraint(equalToConstant: 88).isActive = true
        row.addArrangedSubview(name)
        let slider = NSSlider(value: value, minValue: min, maxValue: max, target: self, action: #selector(sliderChanged(_:)))
        slider.identifier = NSUserInterfaceItemIdentifier(key)
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 260).isActive = true
        row.addArrangedSubview(slider)
        stack.addArrangedSubview(row)
    }

    private func colorHex(_ key: String) -> String {
        switch key {
        case "accent": return store.activeTheme.colors?.accent ?? "#5F9FD6"
        case "accent2": return store.activeTheme.colors?.accent2 ?? "#8B7FE8"
        case "accentHi": return store.activeTheme.colors?.accentHi ?? "#93C7F0"
        case "shell": return store.activeTheme.colors?.shell ?? "#080E18"
        case "sidebar": return store.activeTheme.colors?.sidebar ?? "#040910"
        case "card": return store.activeTheme.colors?.card ?? "#FFFFFF"
        case "text": return store.activeTheme.colors?.text ?? "#EDF4FD"
        case "textDim": return store.activeTheme.colors?.textDim ?? "#A9BCD2"
        case "textDimmer": return store.activeTheme.colors?.textDimmer ?? "#7E92A9"
        case "border": return store.activeTheme.colors?.border ?? "#88B4DC"
        default: return "#FFFFFF"
        }
    }

    @objc private func colorChanged(_ sender: NSColorWell) {
        guard let key = sender.identifier?.rawValue else { return }
        var t = store.activeTheme
        if t.colors == nil { t.colors = ThemeColors() }
        let hex = sender.color.hexString
        switch key {
        case "accent": t.colors?.accent = hex
        case "accent2": t.colors?.accent2 = hex
        case "accentHi": t.colors?.accentHi = hex
        case "shell": t.colors?.shell = hex
        case "sidebar": t.colors?.sidebar = hex
        case "card": t.colors?.card = hex
        case "text": t.colors?.text = hex
        case "textDim": t.colors?.textDim = hex
        case "textDimmer": t.colors?.textDimmer = hex
        case "border": t.colors?.border = hex
        default: break
        }
        store.previewTheme(t)
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        guard let key = sender.identifier?.rawValue else { return }
        var t = store.activeTheme
        let v = sender.doubleValue
        let parts = key.split(separator: ".")
        if parts.count == 2 {
            switch parts[0] {
            case "alpha":
                if t.alpha == nil { t.alpha = ThemeAlpha() }
                switch parts[1] {
                case "shell": t.alpha?.shell = v
                case "sidebar": t.alpha?.sidebar = v
                case "card": t.alpha?.card = v
                case "glass": t.alpha?.glass = v
                default: break
                }
            case "layout":
                if t.layout == nil { t.layout = ThemeLayout() }
                if parts[1] == "sidebarWidth" { t.layout?.sidebarWidth = v }
            case "radius":
                if t.radius == nil { t.radius = ThemeRadius() }
                if parts[1] == "lg" { t.radius?.lg = v }
            default: break
            }
        }
        store.previewTheme(t)
    }

    @objc private func presetClicked(_ sender: NSButton) {
        guard sender.tag < ThemePresets.all.count else { return }
        store.applyTheme(ThemePresets.all[sender.tag])
    }

    @objc private func saveTheme() { store.saveTheme(store.activeTheme) }

    @objc private func resetTheme() { store.saveTheme(AppKitStore.defaultTheme()) }

    @objc private func exportJSON() {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(store.activeTheme) { jsonView.string = String(data: d, encoding: .utf8) ?? "" }
    }

    @objc private func importJSON() {
        guard let d = jsonView.string.data(using: .utf8), let t = try? JSONDecoder().decode(Theme.self, from: d) else { return }
        store.saveTheme(t)
    }
}

private extension AppKitStore {
    var dimTextColor: NSColor { NSColor(hex: activeTheme.colors?.textDimmer ?? "#7E92A9") }
}
