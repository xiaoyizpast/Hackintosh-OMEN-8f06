import Cocoa
import SwiftUI

private let kZfanShowNotification = Notification.Name("com.local.zfan.showPanel")

@MainActor
final class ZfanAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate, NSMenuDelegate {
    private let store = ZfanStore()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var pinnedWindow: NSPanel?
    private var contextMenu: NSMenu!
    private var gpuBoostMenuItem: NSMenuItem?
    private var gpuBoostAutoMenuItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 1. Single-instance guard: never spawn duplicate Zfan icons!
        if let bid = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bid)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if !others.isEmpty {
                DistributedNotificationCenter.default().postNotificationName(
                    kZfanShowNotification, object: nil, userInfo: nil, deliverImmediately: true
                )
                NSApp.terminate(nil)
                return
            }
        }

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(handleExternalShow),
            name: kZfanShowNotification, object: nil
        )

        // 2. Apply saved Dock policy & Appearance
        applyDockPolicy(hide: store.hideDockIcon)
        applyAppearance(store.appearance)

        // 3. Build Popover with SwiftUI G-Helper root view
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = makeHostingController()

        // 4. Build Status Bar Item (left-click toggles popover/window, right-click opens quick menu)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = statusItem.button {
            let img = NSImage(systemSymbolName: "fanblades.fill", accessibilityDescription: "Zfan")
            img?.isTemplate = true
            btn.image = img
            btn.imagePosition = .imageLeading
            btn.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            btn.title = store.statusBarTitle
            btn.target = self
            btn.action = #selector(statusItemClicked(_:))
            btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        buildContextMenu()

        // 5. Wire store callbacks
        store.onStatusBarUpdate = { [weak self] title in
            self?.statusItem.button?.title = title
        }
        store.onAppearanceChange = { [weak self] ap in
            self?.applyAppearance(ap)
        }
        store.onDockPolicyChange = { [weak self] hide in
            self?.applyDockPolicy(hide: hide)
        }

        store.start()

        // Open panel on manual launch (when not started as headless background Login Agent, or when Dock icon visible)
        if !store.hideDockIcon || !isLaunchedByLaunchd() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                self.showPanel()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    // MARK: - Hosting & Windows

    private func makeHostingController() -> NSHostingController<ZfanRootView> {
        let root = ZfanRootView(
            store: store,
            onTogglePin: { [weak self] in self?.togglePinMode() },
            onQuit: { NSApp.terminate(nil) }
        )
        let hc = NSHostingController(rootView: root)
        hc.sizingOptions = [.preferredContentSize]
        return hc
    }

    private func isLaunchedByLaunchd() -> Bool {
        return getppid() == 1 && ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"]?.contains("com.local.fancontrol") == true
    }

    @objc private func handleExternalShow() {
        showPanel()
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            statusItem.menu = contextMenu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
            return
        }
        togglePanel()
    }

    private func togglePanel() {
        if store.isPinnedWindow, let w = pinnedWindow {
            if w.isVisible && w.isKeyWindow {
                w.orderOut(nil)
            } else {
                w.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
            return
        }

        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPanel()
        }
    }

    @objc private func showPanel() {
        if store.isPinnedWindow {
            ensurePinnedWindow()
            pinnedWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        if let btn = statusItem.button {
            popover.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
            store.setPanelVisible(true)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if !store.isPinnedWindow {
            store.setPanelVisible(false)
        }
    }

    private func togglePinMode() {
        if store.isPinnedWindow {
            store.isPinnedWindow = false
            pinnedWindow?.orderOut(nil)
            pinnedWindow = nil
            showPanel()
        } else {
            store.isPinnedWindow = true
            popover.performClose(nil)
            ensurePinnedWindow()
            pinnedWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func ensurePinnedWindow() {
        if pinnedWindow != nil { return }
        let hc = makeHostingController()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 464, height: 520),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "Zfan"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.contentViewController = hc
        panel.delegate = self
        panel.center()
        panel.setFrameAutosaveName("Zfan3PinnedPanel")
        pinnedWindow = panel
        applyAppearance(store.appearance)
    }

    func windowWillClose(_ notification: Notification) {
        // Closing pinned window returns cleanly to menu-bar popover mode
        store.isPinnedWindow = false
        store.setPanelVisible(false)
    }

    // MARK: - Right-Click Quick Context Menu

    private func buildContextMenu() {
        contextMenu = NSMenu()
        contextMenu.delegate = self
        let showItem = NSMenuItem(title: "打开 Zfan 面板", action: #selector(showPanel), keyEquivalent: "")
        showItem.target = self
        contextMenu.addItem(showItem)
        contextMenu.addItem(.separator())

        for mode in PerformanceMode.quickModes {
            let item = NSMenuItem(title: "\(mode.title)（\(mode.subtitle)）", action: #selector(quickModeMenu(_:)), keyEquivalent: "")
            item.representedObject = mode.rawValue
            item.target = self
            contextMenu.addItem(item)
        }

        contextMenu.addItem(.separator())
        let boostItem = NSMenuItem(title: "GPU 满频 (Boost)", action: #selector(quickToggleGPUBoost), keyEquivalent: "")
        boostItem.target = self
        contextMenu.addItem(boostItem)
        gpuBoostMenuItem = boostItem

        let boostAutoItem = NSMenuItem(title: "电源自动联动 GPU 满频", action: #selector(quickToggleGPUBoostAuto), keyEquivalent: "")
        boostAutoItem.target = self
        contextMenu.addItem(boostAutoItem)
        gpuBoostAutoMenuItem = boostAutoItem

        contextMenu.addItem(.separator())
        let autoFan = NSMenuItem(title: "风扇恢复自动 (BIOS)", action: #selector(quickFanAuto), keyEquivalent: "")
        autoFan.target = self
        contextMenu.addItem(autoFan)

        let openLog = NSMenuItem(title: "打开日志目录", action: #selector(quickOpenLog), keyEquivalent: "")
        openLog.target = self
        contextMenu.addItem(openLog)

        contextMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出 Zfan", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        contextMenu.addItem(quitItem)
    }

    func menuWillOpen(_ menu: NSMenu) {
        let avail = store.gpuBoostAvailable
        gpuBoostMenuItem?.isHidden = !avail
        gpuBoostAutoMenuItem?.isHidden = !avail
        if avail {
            gpuBoostMenuItem?.state = store.gpuBoostOn ? .on : .off
            gpuBoostMenuItem?.title = store.gpuBoostOn ? "GPU 满频（已开启）" : "GPU 满频（已关闭）"
            gpuBoostAutoMenuItem?.state = store.gpuBoostAutoPower ? .on : .off
        }
    }

    @objc private func quickToggleGPUBoost() {
        Task { @MainActor in store.toggleGPUBoost() }
    }

    @objc private func quickToggleGPUBoostAuto() {
        Task { @MainActor in store.setGPUBoostAutoPower(!store.gpuBoostAutoPower) }
    }

    @objc private func quickModeMenu(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = PerformanceMode(rawValue: raw) {
            Task { @MainActor in store.selectMode(mode) }
        }
    }

    @objc private func quickFanAuto() {
        Task { @MainActor in store.setFanMode(.auto) }
    }

    @objc private func quickOpenLog() {
        Task { @MainActor in store.openLogFolder() }
    }

    // MARK: - Appearance & Dock Policy

    private func applyAppearance(_ mode: AppAppearance) {
        let nsAp: NSAppearance?
        switch mode {
        case .light: nsAp = NSAppearance(named: .aqua)
        case .dark: nsAp = NSAppearance(named: .darkAqua)
        case .system: nsAp = nil
        }
        NSApp.appearance = nsAp
        pinnedWindow?.appearance = nsAp
        popover?.appearance = nsAp
    }

    private func applyDockPolicy(hide: Bool) {
        NSApp.setActivationPolicy(hide ? .accessory : .regular)
    }
}

// MARK: - Entry Point

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = ZfanAppDelegate()
    app.delegate = delegate
    app.run()
}
