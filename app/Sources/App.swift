import AppKit
import SwiftUI
import Combine

final class SubtitlePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class CaptionHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let preferences = Preferences()
    private lazy var model = TranscriberModel(preferences: preferences)
    private var mainWindow: NSWindow!
    private var settingsWindow: NSWindow?
    private var panel: SubtitlePanel?
    private var statusItem: NSStatusItem!
    private var subscriptions = Set<AnyCancellable>()
    private var statusLabel: NSMenuItem!
    private var startItem: NSMenuItem!
    private var testDirectory: URL?
    private var peakLevel = 0.0
    private var eventCount = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        model.openSettings = { [weak self] in self?.showSettings() }
        model.revealOverlay = { [weak self] in self?.revealCaption() }
        buildMainWindow()
        buildStatusItem()
        preferences.$pinned.sink { [weak self] pinned in self?.panel?.level = pinned ? .floating : .normal }
            .store(in: &subscriptions)
        preferences.$language.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.refreshLanguage()
        }.store(in: &subscriptions)
        model.$phase.sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateStatus(); self?.writeDiagnostics() }
        }.store(in: &subscriptions)
        model.$fileProgress.map { $0 != nil }.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateStatus() }
        }.store(in: &subscriptions)
        model.$liveLines.sink { [weak self] _ in
            self?.eventCount += 1
            DispatchQueue.main.async { self?.writeDiagnostics() }
        }.store(in: &subscriptions)
        model.$level.sink { [weak self] value in
            guard let self else { return }; self.peakLevel = max(self.peakLevel, value)
        }.store(in: &subscriptions)
        mainWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        let arguments = CommandLine.arguments
        if model.isDemo {
            model.loadDemo(); showCaption()
            if let i = arguments.firstIndex(of: "--screenshots"), i + 1 < arguments.count {
                let directory = URL(fileURLWithPath: arguments[i + 1], isDirectory: true)
                Task { await captureDocumentation(to: directory) }
            }
        }
        if !model.isDemo, let index = arguments.firstIndex(of: "--smoke-test"), index + 1 < arguments.count {
            testDirectory = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
            try? FileManager.default.createDirectory(at: testDirectory!, withIntermediateDirectories: true)
            model.diagnosticsDirectory = testDirectory
            var seconds = 22.0
            if let i = arguments.firstIndex(of: "--smoke-seconds"), i + 1 < arguments.count {
                seconds = min(90, max(5, Double(arguments[i + 1]) ?? 22))
            }
            model.start()
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                await model.stop()
                writeDiagnostics(completed: true)
                NSApp.terminate(nil)
            }
        }
    }

    private func buildMainWindow() {
        let view = MainView(model: model, showSettings: { [weak self] in self?.showSettings() },
                            showOverlay: { [weak self] in self?.showCaption() })
        mainWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        mainWindow.title = "Transcriber"
        mainWindow.titleVisibility = .hidden
        mainWindow.titlebarAppearsTransparent = true
        mainWindow.isReleasedWhenClosed = false
        mainWindow.contentMinSize = NSSize(width: 660, height: 490)
        mainWindow.contentView = NSHostingView(rootView: view)
        mainWindow.delegate = self
        mainWindow.center()
        if !model.isDemo { mainWindow.setFrameAutosaveName("TranscriberMain") }
    }

    private func refreshLanguage() {
        buildMenu()
        buildStatusItemMenu()
        mainWindow.contentView = NSHostingView(rootView: MainView(model: model,
            showSettings: { [weak self] in self?.showSettings() }, showOverlay: { [weak self] in self?.showCaption() }))
        settingsWindow?.title = L("设置", "Settings")
        settingsWindow?.contentView = NSHostingView(rootView: SettingsView(preferences: preferences, model: model))
        panel?.title = L("Transcriber 实时字幕", "Transcriber Live Captions")
        if let panel {
            panel.contentView = CaptionHostingView(rootView: CaptionView(model: model, preferences: preferences,
                showSettings: { [weak self] in self?.showSettings() }, hide: { [weak self] in self?.hideCaption() }))
        }
        if model.isDemo { model.loadDemo() }
        updateStatus()
    }

    @objc func showMain() {
        mainWindow.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    @objc func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 536, height: 630),
                styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = L("设置", "Settings")
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(preferences: preferences, model: model))
            window.center()
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    @objc func showCaption() {
        revealCaption()
        // Explicit user actions may focus the controls. Automatic display when
        // transcription starts only orders the panel front, without taking focus.
        panel?.makeKeyAndOrderFront(nil)
    }
    private func revealCaption() {
        if panel == nil {
            let screen = mainWindow.screen ?? NSScreen.main!
            let rect = screen.visibleFrame
            let panel = SubtitlePanel(contentRect: NSRect(x: rect.midX - 340, y: rect.minY + 65, width: 680, height: 205),
                styleMask: [.borderless, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.title = L("Transcriber 实时字幕", "Transcriber Live Captions")
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.hidesOnDeactivate = false
            panel.isFloatingPanel = true
            panel.isMovableByWindowBackground = false
            panel.ignoresMouseEvents = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.level = preferences.pinned ? .floating : .normal
            panel.minSize = NSSize(width: 390, height: 145)
            panel.maxSize = NSSize(width: 1600, height: 700)
            panel.isReleasedWhenClosed = false
            panel.contentView = CaptionHostingView(rootView: CaptionView(model: model, preferences: preferences,
                showSettings: { [weak self] in self?.showSettings() }, hide: { [weak self] in self?.hideCaption() }))
            if !model.isDemo { panel.setFrameAutosaveName("TranscriberCaption") }
            self.panel = panel
        }
        panel?.orderFrontRegardless(); model.overlayVisible = true
    }
    @objc func hideCaption() { panel?.orderOut(nil); model.overlayVisible = false }
    @objc func toggleCaption() { model.overlayVisible ? hideCaption() : showCaption() }
    @objc func toggleRecording() { model.toggle() }
    @objc func copyTranscript() { model.copyText() }
    @objc func exportTranscript() { model.export() }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Transcriber")
        statusItem.button?.toolTip = "Transcriber"
        buildStatusItemMenu()
    }
    private func buildStatusItemMenu() {
        let menu = NSMenu()
        statusLabel = NSMenuItem(title: L("准备就绪", "Ready"), action: nil, keyEquivalent: "")
        menu.addItem(statusLabel); menu.addItem(.separator())
        startItem = add(menu, L("开始转录", "Start"), #selector(toggleRecording))
        add(menu, L("显示主窗口", "Show main window"), #selector(showMain))
        add(menu, L("显示 / 隐藏字幕", "Show / hide captions"), #selector(toggleCaption))
        menu.addItem(.separator())
        add(menu, L("设置…", "Settings…"), #selector(showSettings))
        add(menu, L("退出 Transcriber", "Quit Transcriber"), #selector(NSApplication.terminate(_:)), target: NSApp)
        statusItem.menu = menu
    }
    private func updateStatus() {
        statusLabel?.title = model.status
        startItem?.title = model.isActive ? L("结束转录", "Stop") : L("开始转录", "Start")
        statusItem?.button?.contentTintColor = model.isActive ? NSColor(Palette.accent) : nil
        statusItem?.button?.toolTip = "Transcriber · \(model.status)"
    }
    private func buildMenu() {
        let root = NSMenu()
        let appMenu = NSMenu()
        add(appMenu, L("关于 Transcriber", "About Transcriber"), #selector(NSApplication.orderFrontStandardAboutPanel(_:)), target: NSApp)
        appMenu.addItem(.separator())
        add(appMenu, L("设置…", "Settings…"), #selector(showSettings), key: ",")
        appMenu.addItem(.separator())
        add(appMenu, L("隐藏 Transcriber", "Hide Transcriber"), #selector(NSApplication.hide(_:)), key: "h", target: NSApp)
        add(appMenu, L("退出 Transcriber", "Quit Transcriber"), #selector(NSApplication.terminate(_:)), key: "q", target: NSApp)
        let applicationMenuItem = NSMenuItem()
        applicationMenuItem.submenu = appMenu
        root.addItem(applicationMenuItem)
        let file = NSMenu(title: L("转录", "Transcription"))
        add(file, L("开始 / 结束转录", "Start / stop transcription"), #selector(toggleRecording), key: "r")
        add(file, L("导出文本…", "Export text…"), #selector(exportTranscript), key: "e")
        root.addItem(withTitle: L("转录", "Transcription"), action: nil, keyEquivalent: "").submenu = file
        let edit = NSMenu(title: L("编辑", "Edit"))
        for (title, selector, key) in [(L("撤销", "Undo"), "undo:", "z"), (L("剪切", "Cut"), "cut:", "x"),
            (L("复制", "Copy"), "copy:", "c"), (L("粘贴", "Paste"), "paste:", "v"), (L("全选", "Select All"), "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
        }
        root.addItem(withTitle: L("编辑", "Edit"), action: nil, keyEquivalent: "").submenu = edit
        let windows = NSMenu(title: L("窗口", "Window"))
        add(windows, L("显示主窗口", "Show main window"), #selector(showMain), key: "0")
        add(windows, L("显示 / 隐藏字幕", "Show / hide captions"), #selector(toggleCaption), key: "j")
        windows.addItem(withTitle: L("最小化", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: L("关闭窗口", "Close window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        root.addItem(withTitle: L("窗口", "Window"), action: nil, keyEquivalent: "").submenu = windows
        NSApp.mainMenu = root
    }
    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ selector: Selector, key: String = "", target: AnyObject? = nil) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: key)
        item.target = target ?? self
        return item
    }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleRecording) { return model.phase != .stopping && !model.isTranscribingFile }
        if menuItem.action == #selector(exportTranscript) { return !model.lines.isEmpty }
        return true
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showMain(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.cancelRetranscription()
        model.player.stop()
        if model.isActive {
            Task { await model.stop(); model.saveSession(); sender.reply(toApplicationShouldTerminate: true) }
            return .terminateLater
        }
        model.saveSession()
        return .terminateNow
    }
    /// Render actual native windows using synthetic demo text only.
    private func captureDocumentation(to directory: URL) async {
        guard model.isDemo else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            mainWindow.setContentSize(NSSize(width: 820, height: 640))
            panel?.setContentSize(NSSize(width: 680, height: AppLanguage.isChinese ? 245 : 310))
            try await Task.sleep(for: .milliseconds(600))
            try saveSnapshot(mainWindow, to: directory.appendingPathComponent("main.png"))
            if let panel { try saveSnapshot(panel, to: directory.appendingPathComponent("captions.png")) }
            showSettings()
            try await Task.sleep(for: .milliseconds(600))
            if let settingsWindow {
                try saveSnapshot(settingsWindow, to: directory.appendingPathComponent("appearance.png"))
                let serviceWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 700),
                    styleMask: [.titled, .closable], backing: .buffered, defer: false)
                serviceWindow.isReleasedWhenClosed = false
                serviceWindow.title = L("设置", "Settings")
                serviceWindow.contentView = NSHostingView(rootView: SettingsView(preferences: preferences, model: model, tab: 1))
                serviceWindow.center(); serviceWindow.makeKeyAndOrderFront(nil)
                try await Task.sleep(for: .seconds(1))
                try saveSnapshot(serviceWindow, to: directory.appendingPathComponent("service.png"))
                serviceWindow.close()
            }
        } catch { NSLog("Documentation snapshot failed: %@", error.localizedDescription) }
    }
    private func saveSnapshot(_ window: NSWindow, to url: URL) throws {
        guard let view = window.contentView else { return }
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return }
        try data.write(to: url, options: .atomic)
    }

    private func writeDiagnostics(completed: Bool = false) {
        guard let directory = testDirectory else { return }
        let result: [String: Any] = ["completed": completed, "phase": String(describing: model.phase),
            "text": model.text, "line_count": model.lines.count, "updates": eventCount,
            "peak_level": peakLevel, "overlay_visible": model.overlayVisible,
            "overlay_level": panel?.level.rawValue ?? 0, "transparency": preferences.transparency,
            "duration": model.duration, "notice": model.notice as Any? ?? NSNull(),
            "overlay_window_number": panel?.windowNumber ?? 0]
        if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: directory.appendingPathComponent(completed ? "result.json" : "progress.json"), options: .atomic)
        }
        if completed {
            for (name, view) in [("main-window.png", mainWindow.contentView), ("caption-window.png", panel?.contentView)] {
                if let view, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: bitmap)
                    if let image = bitmap.representation(using: .png, properties: [:]) {
                        try? image.write(to: directory.appendingPathComponent(name))
                    }
                }
            }
        }
    }
}

@main
enum TranscriberApplication {
    @MainActor static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { application.run() }
    }
}
