import AppKit
import SwiftUI
import Combine

@main @MainActor
final class DisplayApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var status: NSStatusItem?
    private var selectionObserver: AnyCancellable?
    private let model = Panel()
    private var screenChange: Task<Void, Never>?
    private var displayWatch: Task<Void, Never>?

    static func main() {
        let app = NSApplication.shared
        let delegate = DisplayApp()
        _ = TypeSet.installed
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 470, height: 550),
            styleMask: [.titled, .resizable, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = appName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = .windowBackgroundColor
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
            rootView: PanelView().environmentObject(model).environment(
                \.locale, Locale(identifier: "zh_Hans_CN")))
        window.contentMinSize = NSSize(width: 428, height: 470)
        window.contentMaxSize = NSSize(width: 660, height: 960)
        window.center()
        window.setFrameAutosaveName("GIGABYTE-compact-2")
        displayWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3), tolerance: .milliseconds(250))
                guard let self, !Task.isCancelled else { return }
                guard window.isVisible, window.occlusionState.contains(.visible), !window.isMiniaturized,
                    window.attachedSheet == nil, !model.busy
                else { continue }
                model.checkDisplayValues()
            }
        }
        selectionObserver = model.$selected.removeDuplicates().sink { [weak self] target in
            self?.buildMenu(for: target)
        }
        show()
        model.refresh()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }
    func buildMenu(for target: Monitor?) {
        let bar = NSMenu()
        let appMenu = NSMenu(title: "GIGABYTE Control Center")
        appMenu.addItem(
            withTitle: "关于 GIGABYTE Control Center",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "隐藏 GIGABYTE Control Center", action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h")
        appMenu.addItem(
            withTitle: "退出 GIGABYTE Control Center", action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        let edit = NSMenu(title: "编辑")
        for (label, selector, key) in [
            ("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("拷贝", "copy:", "c"), ("粘贴", "paste:", "v"),
            ("全选", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: label, action: Selector(selector), keyEquivalent: key)
        }
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        let views = NSMenu(title: "显示器")
        for page in Page.allCases where page == .quick || target?.supports(page) == true {
            let key = page.id < 8 ? String(page.id + 1) : page == .more ? "," : "9"
            let line = views.addItem(withTitle: page.title, action: #selector(jump(_:)), keyEquivalent: key)
            line.target = self
            line.tag = page.id
        }
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = views
        let wm = NSMenu(title: "窗口")
        wm.addItem(withTitle: "显示 GIGABYTE Control Center", action: #selector(show), keyEquivalent: "0")
            .target = self
        wm.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        wm.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = wm
        NSApp.mainMenu = bar
        let item = status ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "display", accessibilityDescription: "GIGABYTE Control Center")
        item.button?.toolTip = target.map { $0.name + " · " + appName } ?? appName
        let menu = NSMenu()
        menu.addItem(withTitle: "显示 GIGABYTE Control Center", action: #selector(show), keyEquivalent: "")
            .target = self
        let shortcuts: [Page] =
            target == nil ? [] : (target?.extended == true ? [.remote, .more] : [.desktop, .profiles])
        if !shortcuts.isEmpty { menu.addItem(.separator()) }
        for page in shortcuts {
            let line = menu.addItem(withTitle: page.title, action: #selector(jump(_:)), keyEquivalent: "")
            line.tag = page.id
            line.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: page.title)
            line.target = self
        }
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "退出 GIGABYTE Control Center", action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "")
        item.menu = menu; status = item
    }
    @objc func jump(_ sender: NSMenuItem) {
        show()
        if window.attachedSheet == nil, let page = Page(rawValue: sender.tag) { model.go(page) }
    }
    @objc func show() {
        NSApp.activate()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show(); return true
    }
    func windowDidBecomeKey(_ notification: Notification) {
        guard NSApp.isActive, window.isVisible else { return }
        model.refreshIfNeeded()
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        if window?.isVisible == true { model.refreshIfNeeded() }
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) { wake() }
    @objc func wake() {
        screenChange?.cancel()
        screenChange = Task {
            try? await Task.sleep(for: .seconds(1.4))
            if Task.isCancelled { return }
            model.current = DesktopModes.current(for: model.selected)
            if window?.isVisible == true { model.refresh() }
        }
    }
}
