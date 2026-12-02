import AppKit
import BaroCore
import Combine
import SwiftUI

final class BaroFloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        orderOut(sender)
    }
}

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let activateNotificationName = Notification.Name("com.baro.monitor.activateDashboard")

    private let settings = BaroSettings()
    private lazy var coordinator = SamplingCoordinator(settings: settings)
    private let hotKeyManager = GlobalHotKeyManager()

    private var statusItem: NSStatusItem!
    private var lastMenuBarSignature: String = ""
    private var dashboardPanel: BaroFloatingPanel?
    private var dashboardHostingController: NSHostingController<DashboardPopoverView>?
    private let panelLayoutState = BaroPanelLayoutState()
    private var isResizeScheduled = false
    private var panelTopAnchorY: CGFloat?
    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?

    private var idleReleaseTimer: Timer?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var appearanceObservation: NSKeyValueObservation?
    private var distributedObservers: [NSObjectProtocol] = []
    private var cancellables = Set<AnyCancellable>()

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        if terminateIfDuplicateInstance() {
            return
        }

        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        observeAppearanceAndInstanceActivation()
        applyGlobalHotKeySetting()

        coordinator.onMenuBarUpdate = { [weak self] data in
            self?.updateStatusCanvas(with: data)
        }
        coordinator.start()

        settings.objectWillChange
            .receive(on: RunLoop.main)
            .debounce(for: .milliseconds(80), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                let lang = self.settings.resolvedLanguage
                self.settingsWindow?.title = BaroL10n.t("Baro 偏好设置", "Baro Preferences", lang: lang)
                self.aboutWindow?.title = BaroL10n.t("关于 Baro", "About Baro", lang: lang)
                self.lastMenuBarSignature = ""
                self.updateStatusCanvas(with: self.coordinator.currentMenuBarRenderData())
                self.applyGlobalHotKeySetting()
            }
            .store(in: &cancellables)
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    public func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
        idleReleaseTimer?.invalidate()
        hotKeyManager.unregister()
        removeMonitors()
        for obs in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
        distributedObservers.removeAll()
        appearanceObservation?.invalidate()
    }

    // MARK: - Single-Instance Guard

    /// 确定性的单实例竞争裁决：优先保留更早启动的实例；同毫秒并发启动时按较小 PID 唯一胜出，杜绝双实例互杀
    nonisolated public static func shouldTerminateAsDuplicate(
        currentPID: pid_t,
        currentLaunchDate: Date?,
        peers: [(pid: pid_t, launchDate: Date?, isTerminated: Bool)]
    ) -> Bool {
        for peer in peers {
            if peer.pid == currentPID || peer.isTerminated {
                continue
            }
            if let myLaunch = currentLaunchDate, let peerLaunch = peer.launchDate, abs(myLaunch.timeIntervalSince(peerLaunch)) > 0.05 {
                if peerLaunch < myLaunch {
                    return true
                }
            } else if peer.pid < currentPID {
                return true
            }
        }
        return false
    }

    private func terminateIfDuplicateInstance() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        let currentLaunch = NSRunningApplication.current.launchDate
        let peerInfos = running.map { (pid: $0.processIdentifier, launchDate: $0.launchDate, isTerminated: $0.isTerminated) }

        if Self.shouldTerminateAsDuplicate(currentPID: currentPID, currentLaunchDate: currentLaunch, peers: peerInfos) {
            DistributedNotificationCenter.default().postNotificationName(
                Self.activateNotificationName,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            NSApp.terminate(nil)
            return true
        }
        return false
    }

    private func observeAppearanceAndInstanceActivation() {
        let center = DistributedNotificationCenter.default()

        let themeObs = center.addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.forceRedrawMenuBar()
            }
        }
        distributedObservers.append(themeObs)

        let activateObs = center.addObserver(
            forName: Self.activateNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.openDashboardFromMenu()
            }
        }
        distributedObservers.append(activateObs)

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.forceRedrawMenuBar()
            }
        }
    }

    private func applyGlobalHotKeySetting() {
        hotKeyManager.configure(
            enabled: settings.enableGlobalHotKey,
            preset: settings.globalHotKeyPreset
        ) { [weak self] in
            self?.toggleDashboardPanel()
        }
    }

    private func forceRedrawMenuBar() {
        lastMenuBarSignature = ""
        updateStatusCanvas(with: coordinator.currentMenuBarRenderData())
    }

    // MARK: - Native Template Image NSStatusItem

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.title = ""
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            updateStatusCanvas(with: coordinator.currentMenuBarRenderData())
        }
    }

    private func updateStatusCanvas(with data: MenuBarRenderData) {
        guard let button = statusItem.button else { return }
        let appearance = button.effectiveAppearance
        let sig = MenuBarImageRenderer.renderSignature(data: data, settings: settings, appearance: appearance)
        guard sig != lastMenuBarSignature else { return }
        lastMenuBarSignature = sig

        let image = MenuBarImageRenderer.render(data: data, settings: settings, appearance: appearance)
        button.image = image
        if abs(image.size.width - statusItem.length) >= 0.5 {
            statusItem.length = image.size.width
        }
    }

    @objc private func handleStatusItemClick(_ sender: Any?) {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu()
            return
        }
        toggleDashboardPanel()
    }

    private func showContextMenu() {
        let lang = settings.resolvedLanguage
        let menu = NSMenu()

        let openItem = NSMenuItem(
            title: BaroL10n.t("打开晴雨表仪表盘", "Open Baro Dashboard", lang: lang),
            action: #selector(openDashboardFromMenu),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let copyItem = NSMenuItem(
            title: BaroL10n.t("复制系统快照", "Copy System Snapshot", lang: lang),
            action: #selector(copySnapshotFromMenu),
            keyEquivalent: ""
        )
        copyItem.target = self
        menu.addItem(copyItem)

        let settingsItem = NSMenuItem(
            title: BaroL10n.t("偏好设置…", "Preferences…", lang: lang),
            action: #selector(openSettingsFromMenu),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let styleParent = NSMenuItem(
            title: BaroL10n.t("菜单栏模式", "Menu Bar Style", lang: lang),
            action: nil,
            keyEquivalent: ""
        )
        let styleSubmenu = NSMenu()
        for style in MenuBarStyle.allCases {
            let item = NSMenuItem(
                title: BaroL10n.menuBarStyleTitle(style, lang: lang),
                action: #selector(selectMenuBarStyle(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = style.rawValue
            item.state = settings.menuBarStyle == style ? .on : .off
            styleSubmenu.addItem(item)
        }
        styleParent.submenu = styleSubmenu
        menu.addItem(styleParent)

        let iconToggleItem = NSMenuItem(
            title: BaroL10n.t("显示晴雨表图标", "Show Barometer Icon", lang: lang),
            action: #selector(toggleMenuBarIconFromMenu),
            keyEquivalent: ""
        )
        iconToggleItem.target = self
        iconToggleItem.state = settings.showMenuBarIcon ? .on : .off
        menu.addItem(iconToggleItem)

        menu.addItem(.separator())

        let guideItem = NSMenuItem(
            title: BaroL10n.t("使用指南", "User Guide", lang: lang),
            action: #selector(openUserGuideFromMenu),
            keyEquivalent: ""
        )
        guideItem.target = self
        menu.addItem(guideItem)

        let aboutItem = NSMenuItem(
            title: BaroL10n.t("关于 Baro", "About Baro", lang: lang),
            action: #selector(openAboutFromMenu),
            keyEquivalent: ""
        )
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: BaroL10n.t("退出 Baro", "Quit Baro", lang: lang),
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openDashboardFromMenu() {
        if dashboardPanel?.isVisible != true {
            toggleDashboardPanel()
        }
    }

    @objc private func copySnapshotFromMenu() {
        let lang = settings.resolvedLanguage
        let hostInfo = coordinator.hostInfo
        coordinator.captureFreshSnapshot { snap, health in
            let text = SnapshotExporter.formatPlainText(hostInfo: hostInfo, snapshot: snap, health: health, lang: lang)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    @objc private func openSettingsFromMenu() {
        openSettingsWindow()
    }

    @objc private func selectMenuBarStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let chosen = MenuBarStyle(rawValue: raw) else { return }
        settings.menuBarStyle = chosen
        forceRedrawMenuBar()
    }

    @objc private func toggleMenuBarIconFromMenu() {
        settings.showMenuBarIcon.toggle()
        forceRedrawMenuBar()
    }

    @objc private func openUserGuideFromMenu() {
        let lang = settings.resolvedLanguage
        let urlStr = lang == .zhHans
            ? "https://github.com/seaskyx2/Baro/blob/main/docs/USER_GUIDE.md"
            : "https://github.com/seaskyx2/Baro/blob/main/docs/USER_GUIDE.en.md"
        if let url = URL(string: urlStr) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openAboutFromMenu() {
        openAboutWindow()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Floating Liquid Glass Panel + Idle Memory Release

    private func toggleDashboardPanel() {
        if let panel = dashboardPanel, panel.isVisible {
            closeDashboardPanel()
        } else {
            showDashboardPanel()
        }
    }

    private func ensureDashboardPanel() -> BaroFloatingPanel {
        if let existing = dashboardPanel {
            return existing
        }

        let rootView = DashboardPopoverView(
            coordinator: coordinator,
            settings: settings,
            panelLayoutState: panelLayoutState,
            onOpenSettings: { [weak self] in
                self?.closeDashboardPanel()
                self?.openSettingsWindow()
            },
            onLayoutChanged: { [weak self] in
                self?.scheduleResizePanelKeepingTopAnchor()
            }
        )

        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = [.intrinsicContentSize]
        let fitting = hosting.view.fittingSize

        let panel = BaroFloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: BaroLayout.panelWidth, height: max(320, fitting.height)),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentViewController = hosting
        panel.delegate = self

        self.dashboardHostingController = hosting
        self.dashboardPanel = panel
        return panel
    }

    private func showDashboardPanel() {
        idleReleaseTimer?.invalidate()
        idleReleaseTimer = nil

        let panel = ensureDashboardPanel()
        coordinator.setPanelOpen(true)

        positionPanelBelowStatusItem(panel)
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in
            self?.resizePanelKeepingTopAnchor()
        }
        installDismissMonitors()
    }

    private func closeDashboardPanel() {
        dashboardPanel?.orderOut(nil)
        coordinator.setPanelOpen(false)
        removeMonitors()
        scheduleIdlePanelRelease()
    }

    private func scheduleIdlePanelRelease() {
        idleReleaseTimer?.invalidate()
        let timer = Timer(timeInterval: 20.0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.dashboardPanel?.isVisible != true else { return }
                self.dashboardPanel?.contentViewController = nil
                self.dashboardPanel?.delegate = nil
                self.dashboardPanel = nil
                self.dashboardHostingController = nil
            }
        }
        timer.tolerance = 5.0
        RunLoop.main.add(timer, forMode: .common)
        idleReleaseTimer = timer
    }

    private func statusButtonAnchorGeometry() -> (topY: CGFloat, midX: CGFloat, screen: NSScreen?)? {
        guard let button = statusItem?.button,
              let buttonWindow = button.window else {
            return nil
        }
        let buttonFrameInWindow = button.convert(button.bounds, to: nil)
        let buttonScreenRect = buttonWindow.convertToScreen(buttonFrameInWindow)
        let targetScreen = buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens.first
        return (topY: buttonScreenRect.minY - 6, midX: buttonScreenRect.midX, screen: targetScreen)
    }

    private func positionPanelBelowStatusItem(_ panel: NSPanel) {
        guard let anchor = statusButtonAnchorGeometry() else { return }
        self.panelTopAnchorY = anchor.topY

        let visible = anchor.screen?.visibleFrame
        let maxHeight = max(260, (visible?.height ?? 860) - 24)
        panelLayoutState.maxContentHeight = maxHeight
        dashboardHostingController?.view.layoutSubtreeIfNeeded()
        let fittingSize = dashboardHostingController?.view.fittingSize ?? CGSize(width: BaroLayout.panelWidth, height: 480)
        let width: CGFloat = BaroLayout.panelWidth
        let height = min(maxHeight, max(240, ceil(fittingSize.height)))

        var x = anchor.midX - width / 2.0
        if let visible {
            x = min(x, visible.maxX - width - 8)
            x = max(x, visible.minX + 8)
        }
        let minAllowedY = (visible?.minY ?? 0) + 6
        let y = max(minAllowedY, anchor.topY - height)

        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }

    private func scheduleResizePanelKeepingTopAnchor() {
        guard !isResizeScheduled else { return }
        isResizeScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isResizeScheduled = false
            self.resizePanelKeepingTopAnchor()
        }
    }

    private func resizePanelKeepingTopAnchor() {
        guard let panel = dashboardPanel, panel.isVisible,
              let hosting = dashboardHostingController else { return }

        let anchor = statusButtonAnchorGeometry()
        let topY = anchor?.topY ?? panelTopAnchorY ?? panel.frame.maxY
        panelTopAnchorY = topY

        let visible = (anchor?.screen ?? panel.screen ?? NSScreen.main)?.visibleFrame
        let maxHeight = max(260, (visible?.height ?? 860) - 24)
        if abs(panelLayoutState.maxContentHeight - maxHeight) >= 0.5 {
            panelLayoutState.maxContentHeight = maxHeight
        }
        hosting.view.layoutSubtreeIfNeeded()

        let newHeight = min(maxHeight, max(240, ceil(hosting.view.fittingSize.height)))

        var frame = panel.frame
        let minAllowedY = (visible?.minY ?? 0) + 6
        let newOriginY = max(minAllowedY, topY - newHeight)
        guard abs(frame.size.height - newHeight) >= 0.5 || abs(frame.origin.y - newOriginY) >= 0.5 else {
            return
        }
        frame.size.height = newHeight
        frame.origin.y = newOriginY
        panel.setFrame(frame, display: true, animate: false)
    }

    public func windowDidResignKey(_ notification: Notification) {
        if let win = notification.object as? NSWindow, win === dashboardPanel {
            closeDashboardPanel()
        }
    }

    public func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        if win === settingsWindow {
            DispatchQueue.main.async { [weak self] in
                if self?.settingsWindow === win {
                    self?.settingsWindow = nil
                }
            }
        } else if win === aboutWindow {
            DispatchQueue.main.async { [weak self] in
                if self?.aboutWindow === win {
                    self?.aboutWindow = nil
                }
            }
        }
    }

    private func installDismissMonitors() {
        removeMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.closeDashboardPanel()
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.closeDashboardPanel()
                return nil
            }
            return event
        }
    }

    private func removeMonitors() {
        if let global = globalClickMonitor {
            NSEvent.removeMonitor(global)
            globalClickMonitor = nil
        }
        if let local = localKeyMonitor {
            NSEvent.removeMonitor(local)
            localKeyMonitor = nil
        }
    }

    // MARK: - Settings & About Windows

    /// 供打开设置及单元测试验证关闭生命周期不触发过度释放崩溃
    public func openSettingsWindowForTesting() -> NSWindow? {
        openSettingsWindow()
        return settingsWindow
    }

    private func openSettingsWindow() {
        if let existing = settingsWindow {
            NSApplication.shared.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let lang = settings.resolvedLanguage
        let hosting = NSHostingController(rootView: SettingsView(settings: settings, hotKeyManager: hotKeyManager))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 460),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.title = BaroL10n.t("Baro 偏好设置", "Baro Preferences", lang: lang)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        self.settingsWindow = window
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func openAboutWindow() {
        if let existing = aboutWindow {
            NSApplication.shared.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let lang = settings.resolvedLanguage
        let hosting = NSHostingController(rootView: AboutBaroView(settings: settings))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.title = BaroL10n.t("关于 Baro", "About Baro", lang: lang)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        self.aboutWindow = window
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
