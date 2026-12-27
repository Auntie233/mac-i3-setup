import AppKit
import Foundation

// MARK: - Models

struct LauncherItem: Decodable {
    let title: String
    let subtitle: String?
    let tag: String?
    let keywords: [String]?
    let icon_app: String?
    let swatch: String?
    let command: [String]
}

struct LauncherConfig: Decodable {
    let items: [LauncherItem]
}

struct ThemeColors: Decodable {
    let background: String
    let foreground: String
    let cursor: String
    let selection: String
}

struct ThemeEntry: Decodable {
    let id: String
    let mode: String
    let active_border: String
    let terminal_colors: ThemeColors
}

struct ThemesManifest: Decodable {
    let themes: [ThemeEntry]
}

struct Palette {
    let isDark: Bool
    let bg: NSColor
    let fg: NSColor
    let muted: NSColor
    let accent: NSColor
    let border: NSColor
    let selection: NSColor

    static func loadCurrent() -> Palette {
        let cfgDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/tai-themes")
        let currentId = (try? String(contentsOf: cfgDir.appendingPathComponent("current"), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "tai-night-ferry"
        if let data = try? Data(contentsOf: cfgDir.appendingPathComponent("themes.json")),
           let manifest = try? JSONDecoder().decode(ThemesManifest.self, from: data) {
            let entry = manifest.themes.first(where: { $0.id == currentId }) ?? manifest.themes.first
            if let t = entry {
                let isDark = (t.mode == "dark")
                let bg = colorFromHex(t.terminal_colors.background, alpha: 0.90)
                let fg = colorFromHex(t.terminal_colors.foreground, alpha: 1.0)
                let muted = colorFromHex(t.terminal_colors.foreground, alpha: 0.56)
                let accent = colorFromHex(t.terminal_colors.cursor, alpha: 1.0)
                let border = colorFromARGBHex(t.active_border)
                let selection = colorFromHex(t.terminal_colors.selection, alpha: isDark ? 0.85 : 0.78)
                return Palette(isDark: isDark, bg: bg, fg: fg, muted: muted, accent: accent, border: border, selection: selection)
            }
        }
        return Palette(
            isDark: true,
            bg: colorFromHex("#14191C", alpha: 0.90),
            fg: colorFromHex("#EFE7D6", alpha: 1.0),
            muted: colorFromHex("#A0AEAE", alpha: 0.75),
            accent: colorFromHex("#FF7652", alpha: 1.0),
            border: colorFromHex("#B64026", alpha: 1.0),
            selection: colorFromHex("#354548", alpha: 0.85)
        )
    }
}

func colorFromHex(_ hex: String, alpha: CGFloat = 1.0) -> NSColor {
    let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    let val = UInt32(cleaned, radix: 16) ?? 0
    return NSColor(
        srgbRed: CGFloat((val >> 16) & 0xFF) / 255.0,
        green: CGFloat((val >> 8) & 0xFF) / 255.0,
        blue: CGFloat(val & 0xFF) / 255.0,
        alpha: alpha
    )
}

func colorFromARGBHex(_ hex: String) -> NSColor {
    var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if cleaned.hasPrefix("0x") || cleaned.hasPrefix("0X") {
        cleaned = String(cleaned.dropFirst(2))
    }
    if cleaned.count == 8, let val = UInt32(cleaned, radix: 16) {
        return NSColor(
            srgbRed: CGFloat((val >> 16) & 0xFF) / 255.0,
            green: CGFloat((val >> 8) & 0xFF) / 255.0,
            blue: CGFloat(val & 0xFF) / 255.0,
            alpha: CGFloat((val >> 24) & 0xFF) / 255.0
        )
    }
    return colorFromHex(cleaned)
}

// MARK: - Custom Views

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class LauncherRowView: NSTableRowView {
    var selectionBg: NSColor = .selectedContentBackgroundColor
    var accentColor: NSColor = .controlAccentColor

    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        let inset = bounds.insetBy(dx: 8, dy: 2)
        let path = NSBezierPath(roundedRect: inset, xRadius: 8, yRadius: 8)
        selectionBg.setFill()
        path.fill()

        let bar = NSBezierPath(roundedRect: NSRect(x: inset.minX + 1, y: inset.minY + 6, width: 3, height: inset.height - 12), xRadius: 1.5, yRadius: 1.5)
        accentColor.setFill()
        bar.fill()
    }
}

final class SwatchView: NSView {
    var swatchColor: NSColor = .white {
        didSet { needsDisplay = true }
    }
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 4, dy: 4)
        let path = NSBezierPath(ovalIn: rect)
        swatchColor.setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 1.0
        path.stroke()
    }
}

// MARK: - App Delegate

final class LauncherAppDelegate: NSObject, NSApplicationDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    private var panel: LauncherPanel!
    private var blurView: NSVisualEffectView!
    private var tintView: NSView!
    private var promptLabel: NSTextField!
    private var searchField: NSTextField!
    private var divider: NSView!
    private var scrollView: NSScrollView!
    private var tableView: NSTableView!

    private var allItems: [LauncherItem] = []
    private var filteredItems: [LauncherItem] = []
    private var palette: Palette = .loadCurrent()
    private var iconCache: [String: NSImage] = [:]
    private var signalSource: DispatchSourceSignal?

    private let panelWidth: CGFloat = 560
    private let headerHeight: CGFloat = 54
    private let rowHeight: CGFloat = 44
    private let maxVisibleRows: Int = 8

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        writePidFile()
        buildUI()
        setupSignalHandler()

        if CommandLine.arguments.contains("--show") {
            showLauncher()
        }
    }

    private func writePidFile() {
        let pid = "\(ProcessInfo.processInfo.processIdentifier)\n"
        try? pid.write(toFile: "/tmp/tai-launcher.pid", atomically: true, encoding: .utf8)
    }

    private func setupSignalHandler() {
        signal(SIGUSR1, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        src.setEventHandler { [weak self] in
            self?.toggleLauncher()
        }
        src.resume()
        self.signalSource = src
    }

    private func buildUI() {
        let initialRect = NSRect(x: 0, y: 0, width: panelWidth, height: 420)
        panel = LauncherPanel(
            contentRect: initialRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self

        let root = NSView(frame: initialRect)
        root.wantsLayer = true
        root.layer?.cornerRadius = 14
        root.layer?.masksToBounds = true
        panel.contentView = root

        blurView = NSVisualEffectView(frame: initialRect)
        blurView.autoresizingMask = [.width, .height]
        blurView.blendingMode = .behindWindow
        blurView.state = .active
        root.addSubview(blurView)

        tintView = NSView(frame: initialRect)
        tintView.autoresizingMask = [.width, .height]
        tintView.wantsLayer = true
        root.addSubview(tintView)

        promptLabel = NSTextField(labelWithString: "›")
        promptLabel.font = NSFont.systemFont(ofSize: 22, weight: .semibold)
        promptLabel.translatesAutoresizingMaskIntoConstraints = false
        tintView.addSubview(promptLabel)

        searchField = NSTextField(frame: .zero)
        searchField.isBordered = false
        searchField.isBezeled = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.font = NSFont.systemFont(ofSize: 17, weight: .regular)
        searchField.placeholderString = "搜索应用或主题…"
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        tintView.addSubview(searchField)

        divider = NSView(frame: .zero)
        divider.wantsLayer = true
        divider.translatesAutoresizingMaskIntoConstraints = false
        tintView.addSubview(divider)

        tableView = NSTableView(frame: .zero)
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.rowHeight = rowHeight
        tableView.selectionHighlightStyle = .regular
        tableView.focusRingType = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.action = #selector(tableClicked)
        tableView.target = self

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        col.width = panelWidth
        tableView.addTableColumn(col)

        scrollView = NSScrollView(frame: .zero)
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = tableView
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        tintView.addSubview(scrollView)

        NSLayoutConstraint.activate([
            promptLabel.leadingAnchor.constraint(equalTo: tintView.leadingAnchor, constant: 18),
            promptLabel.topAnchor.constraint(equalTo: tintView.topAnchor, constant: 12),
            promptLabel.widthAnchor.constraint(equalToConstant: 18),

            searchField.leadingAnchor.constraint(equalTo: promptLabel.trailingAnchor, constant: 8),
            searchField.trailingAnchor.constraint(equalTo: tintView.trailingAnchor, constant: -16),
            searchField.centerYAnchor.constraint(equalTo: promptLabel.centerYAnchor, constant: 1),

            divider.topAnchor.constraint(equalTo: tintView.topAnchor, constant: headerHeight),
            divider.leadingAnchor.constraint(equalTo: tintView.leadingAnchor, constant: 12),
            divider.trailingAnchor.constraint(equalTo: tintView.trailingAnchor, constant: -12),
            divider.heightAnchor.constraint(equalToConstant: 1),

            scrollView.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 6),
            scrollView.leadingAnchor.constraint(equalTo: tintView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: tintView.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: tintView.bottomAnchor, constant: -8),
        ])
    }

    private func reloadDataAndTheme() {
        palette = Palette.loadCurrent()

        let cfgURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/tai-themes/launcher.json")
        if let data = try? Data(contentsOf: cfgURL),
           let cfg = try? JSONDecoder().decode(LauncherConfig.self, from: data) {
            allItems = cfg.items
        }

        panel.appearance = NSAppearance(named: palette.isDark ? .darkAqua : .aqua)
        blurView.material = palette.isDark ? .hudWindow : .popover
        tintView.layer?.backgroundColor = palette.bg.cgColor
        panel.contentView?.layer?.borderColor = palette.border.cgColor
        panel.contentView?.layer?.borderWidth = 1.5

        promptLabel.textColor = palette.accent
        searchField.textColor = palette.fg
        searchField.placeholderAttributedString = NSAttributedString(
            string: "搜索应用或主题…",
            attributes: [.foregroundColor: palette.muted, .font: NSFont.systemFont(ofSize: 17)]
        )
        divider.layer?.backgroundColor = palette.fg.withAlphaComponent(0.12).cgColor
    }

    private func applyFilter(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            filteredItems = allItems
        } else {
            let tokens = q.split(separator: " ").map(String.init)
            filteredItems = allItems.filter { item in
                let haystack = ([item.title, item.subtitle ?? "", item.tag ?? ""] + (item.keywords ?? []))
                    .joined(separator: " ")
                    .lowercased()
                return tokens.allSatisfy { haystack.contains($0) }
            }
        }
        tableView.reloadData()
        if !filteredItems.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            tableView.scrollRowToVisible(0)
        }
        resizePanelToFit()
    }

    private func resizePanelToFit() {
        let rows = max(1, min(filteredItems.count, maxVisibleRows))
        let totalHeight = headerHeight + 1 + 6 + CGFloat(rows) * rowHeight + 10
        let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main
        guard let scr = screen else { return }
        let vf = scr.visibleFrame
        let x = vf.midX - panelWidth / 2
        let topY = vf.minY + vf.height * 0.78
        let y = max(vf.minY + 20, topY - totalHeight)
        panel.setFrame(NSRect(x: x, y: y, width: panelWidth, height: totalHeight), display: true)
    }

    private func toggleLauncher() {
        if panel.isVisible {
            hideLauncher()
        } else {
            showLauncher()
        }
    }

    private func showLauncher() {
        reloadDataAndTheme()
        searchField.stringValue = ""
        applyFilter("")
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(searchField)
        if let editor = searchField.currentEditor() as? NSTextView {
            editor.insertionPointColor = palette.accent
        }
    }

    private func hideLauncher() {
        panel.orderOut(nil)
        NSApp.hide(nil)
    }

    private func launchSelected() {
        let row = tableView.selectedRow
        guard row >= 0 && row < filteredItems.count else {
            hideLauncher()
            return
        }
        let item = filteredItems[row]
        panel.orderOut(nil)
        DispatchQueue.global(qos: .userInitiated).async {
            guard let exe = item.command.first else { return }
            let proc = Process()
            if exe.hasPrefix("/") {
                proc.executableURL = URL(fileURLWithPath: exe)
                proc.arguments = Array(item.command.dropFirst())
            } else {
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                proc.arguments = item.command
            }
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try? proc.run()
        }
    }

    @objc private func tableClicked() {
        if tableView.clickedRow >= 0 {
            tableView.selectRowIndexes(IndexSet(integer: tableView.clickedRow), byExtendingSelection: false)
            launchSelected()
        }
    }

    // MARK: - Window & TextField Delegates

    func windowDidResignKey(_ notification: Notification) {
        if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        applyFilter(searchField.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertTab(_:)):
            guard !filteredItems.isEmpty else { return true }
            let next = (tableView.selectedRow + 1) % filteredItems.count
            tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
            tableView.scrollRowToVisible(next)
            return true
        case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.insertBacktab(_:)):
            guard !filteredItems.isEmpty else { return true }
            let prev = (tableView.selectedRow - 1 + filteredItems.count) % filteredItems.count
            tableView.selectRowIndexes(IndexSet(integer: prev), byExtendingSelection: false)
            tableView.scrollRowToVisible(prev)
            return true
        case #selector(NSResponder.insertNewline(_:)):
            launchSelected()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            hideLauncher()
            return true
        default:
            return false
        }
    }

    // MARK: - TableView DataSource & Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        filteredItems.count
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rv = LauncherRowView()
        rv.selectionBg = palette.selection
        rv.accentColor = palette.accent
        return rv
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = filteredItems[row]
        let cell = NSView(frame: NSRect(x: 0, y: 0, width: panelWidth, height: rowHeight))

        if let appPath = item.icon_app {
            let img: NSImage
            if let cached = iconCache[appPath] {
                img = cached
            } else {
                img = NSWorkspace.shared.icon(forFile: appPath)
                img.size = NSSize(width: 24, height: 24)
                iconCache[appPath] = img
            }
            let iv = NSImageView(image: img)
            iv.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(iv)
            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 20),
                iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: 24),
                iv.heightAnchor.constraint(equalToConstant: 24),
            ])
        } else if let hex = item.swatch {
            let sw = SwatchView(frame: .zero)
            sw.swatchColor = colorFromHex(hex)
            sw.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(sw)
            NSLayoutConstraint.activate([
                sw.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 20),
                sw.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                sw.widthAnchor.constraint(equalToConstant: 24),
                sw.heightAnchor.constraint(equalToConstant: 24),
            ])
        }

        let titleLbl = NSTextField(labelWithString: item.title)
        titleLbl.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        titleLbl.textColor = palette.fg
        titleLbl.lineBreakMode = .byTruncatingTail
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(titleLbl)

        let subLbl = NSTextField(labelWithString: item.subtitle ?? "")
        subLbl.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        subLbl.textColor = palette.muted
        subLbl.lineBreakMode = .byTruncatingTail
        subLbl.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(subLbl)

        let tagLbl = NSTextField(labelWithString: item.tag ?? "")
        tagLbl.font = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .medium)
        tagLbl.textColor = palette.muted
        tagLbl.alignment = .right
        tagLbl.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(tagLbl)

        NSLayoutConstraint.activate([
            titleLbl.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 54),
            titleLbl.topAnchor.constraint(equalTo: cell.topAnchor, constant: 6),
            titleLbl.trailingAnchor.constraint(lessThanOrEqualTo: tagLbl.leadingAnchor, constant: -10),

            subLbl.leadingAnchor.constraint(equalTo: titleLbl.leadingAnchor),
            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 1),
            subLbl.trailingAnchor.constraint(lessThanOrEqualTo: tagLbl.leadingAnchor, constant: -10),

            tagLbl.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -20),
            tagLbl.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            tagLbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])

        return cell
    }
}

let app = NSApplication.shared
let delegate = LauncherAppDelegate()
app.delegate = delegate
app.run()
