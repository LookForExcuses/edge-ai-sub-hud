import AppKit
import Combine
import SwiftUI
import EdgeHUDCore

final class TopMenuBarDropdownPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class DarkSettingsWindowController: NSWindowController {
    init(viewModel: HUDViewModel) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 610),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "EdgeAISubHUD: Настройки и нейросети"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(red: 0.043, green: 0.051, blue: 0.071, alpha: 1.0)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: DockSettingsRootView(viewModel: viewModel))
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showCenteredOnScreen(statusButtonRect: CGRect?) {
        if let window,
           let screen = statusButtonRect.flatMap({ r in NSScreen.screens.first { $0.frame.intersects(r) } })
           ?? NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let size = CGSize(width: 820, height: 610)
            let x = visible.midX - size.width / 2.0
            let y = visible.maxY - size.height - 28
            window.setFrame(NSRect(x: x, y: max(visible.minY + 14, y), width: size.width, height: size.height), display: true)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
final class DockHUDPanelController: NSObject {
    private let viewModel: HUDViewModel
    private let panel: TopMenuBarDropdownPanel
    private let panelSize = CGSize(width: 720, height: 340)
    private var settingsWindowController: DarkSettingsWindowController?

    nonisolated(unsafe) private var globalMouseMonitor: Any?
    nonisolated(unsafe) private var localMouseMonitor: Any?
    private var collapseTimer: Timer?
    private var pendingOrderOutWorkItem: DispatchWorkItem?
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []

    init(viewModel: HUDViewModel) {
        self.viewModel = viewModel

        self.panel = TopMenuBarDropdownPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        let hostingView = NSHostingView(rootView: DockAnimatedHUDRootView(viewModel: viewModel))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.contentView = hostingView

        viewModel.onOpenSettingsWindow = { [weak self] tab in
            self?.openSettingsWindow(tab: tab)
        }
        viewModel.onMenuBarIconNeedsRefresh = { [weak self] plans in
            self?.refreshMenuBarIcon(plans: plans)
        }
        viewModel.onPresentMenuBarCapsule = { [weak self] in
            self?.presentPinnedFromMenuBar()
        }

        viewModel.$isDockPinned
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.evaluateCursorPosition()
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        setupMainMenu()
        setupMenuBarItem()
        installMouseMonitors()
    }

    deinit {
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
    }

    func handleInitialLaunch() {
        // Starts quietly tucked inside the top Menu Bar dot; opens settings on first empty run
        if viewModel.plans.isEmpty {
            openSettingsWindow(tab: .catalog)
        }
    }

    func openSettingsWindow(tab: SettingsTab = .catalog) {
        viewModel.settingsTab = tab
        if settingsWindowController == nil {
            settingsWindowController = DarkSettingsWindowController(viewModel: viewModel)
        }
        settingsWindowController?.showCenteredOnScreen(statusButtonRect: currentStatusButtonScreenRect())
    }

    @objc private func screenChanged() {
        if panel.isVisible {
            positionPanelUnderStatusButton()
        }
    }

    private func setupMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = LiveDockIconRenderer.renderMenuBarIcon(plans: viewModel.plans)
            button.toolTip = "EdgeAISubHUD: наведите или нажмите (ПКМ: меню)"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
    }

    private func refreshMenuBarIcon(plans: [SubscriptionPlan]) {
        statusItem?.button?.image = LiveDockIconRenderer.renderMenuBarIcon(plans: plans)
    }

    private func currentStatusButtonScreenRect() -> CGRect? {
        guard let button = statusItem?.button, let buttonWindow = button.window else {
            return nil
        }
        let rectInWindow = button.convert(button.bounds, to: nil)
        return buttonWindow.convertToScreen(rectInWindow)
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenuBarContextMenu()
            return
        }

        if viewModel.isDockPinned && viewModel.isDockExpanded {
            collapseAndHideToMenuBar()
        } else {
            presentPinnedFromMenuBar()
        }
    }

    private func showMenuBarContextMenu() {
        guard let statusItem, let button = statusItem.button else { return }
        let menu = NSMenu()
        let items: [(String, Selector, String)] = [
            ("Показать / Закрепить виджет", #selector(menuToggleCapsule), ""),
            ("Настройки: выбрать нейросети...", #selector(menuOpenCatalog), ","),
            ("Подключить живые API...", #selector(menuOpenLiveApis), ""),
            ("Настройка через AI-агента...", #selector(menuOpenAgent), ""),
            ("Синхронизировать живые API", #selector(menuSyncApis), "r"),
            ("Обновить локальные CLI-логи", #selector(menuScanTelemetry), "")
        ]
        for (title, action, key) in items {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(NSMenuItem.separator())
        let quit = NSMenuItem(title: "Выйти", action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    private func presentPinnedFromMenuBar() {
        pendingOrderOutWorkItem?.cancel()
        pendingOrderOutWorkItem = nil
        collapseTimer?.invalidate()
        collapseTimer = nil

        positionPanelUnderStatusButton()
        panel.orderFrontRegardless()
        panel.ignoresMouseEvents = false
        viewModel.expandPinned()
    }

    private func expandHoverFromMenuBar() {
        pendingOrderOutWorkItem?.cancel()
        pendingOrderOutWorkItem = nil
        collapseTimer?.invalidate()
        collapseTimer = nil

        if !panel.isVisible {
            positionPanelUnderStatusButton()
            panel.orderFrontRegardless()
        }
        panel.ignoresMouseEvents = false
        viewModel.setHoveredHUD(true)
    }

    private func collapseAndHideToMenuBar() {
        collapseTimer?.invalidate()
        collapseTimer = nil
        pendingOrderOutWorkItem?.cancel()

        viewModel.collapseCompletely()
        panel.ignoresMouseEvents = true

        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.viewModel.isDockExpanded else { return }
            self.panel.orderOut(nil)
        }
        pendingOrderOutWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: work)
    }

    private func positionPanelUnderStatusButton() {
        let buttonRect = currentStatusButtonScreenRect()
        let screen = buttonRect.flatMap { r in NSScreen.screens.first { $0.frame.intersects(r) } }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }

        let fallbackButton = CGRect(
            x: screen.visibleFrame.maxX - 180,
            y: screen.visibleFrame.maxY + 2,
            width: 28,
            height: 22
        )
        let anchorRect = buttonRect ?? fallbackButton

        let placement = DockPopoverPlacement.computeTopMenuBarPlacement(
            panelSize: panelSize,
            estimatedCapsuleWidth: viewModel.estimatedCapsuleWidth,
            statusButtonRect: anchorRect,
            visibleFrame: screen.visibleFrame
        )
        viewModel.capsuleCenterInPanelX = placement.capsuleCenterInPanelX
        viewModel.caretOffsetX = placement.caretOffsetX
        panel.setFrame(placement.panelFrame, display: true)
    }

    private func installMouseMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            Task { @MainActor in
                self?.evaluateCursorPosition()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            Task { @MainActor in
                self?.evaluateCursorPosition()
            }
            return event
        }
    }

    private func evaluateCursorPosition() {
        let mouse = NSEvent.mouseLocation
        let buttonHoverZone: CGRect
        if let btn = currentStatusButtonScreenRect() {
            buttonHoverZone = CGRect(
                x: btn.minX - 6,
                y: btn.minY - 12,
                width: btn.width + 12,
                height: btn.height + 16
            )
        } else {
            buttonHoverZone = .zero
        }

        let isOverButton = buttonHoverZone.contains(mouse)

        if !viewModel.isDockExpanded {
            panel.ignoresMouseEvents = true
            if isOverButton {
                expandHoverFromMenuBar()
            }
            return
        }

        // Expanded: compute exact dropdown capsule + callout hit rects below the Menu Bar icon
        let frame = panel.frame
        let capCenterScreenX = frame.minX + viewModel.capsuleCenterInPanelX
        let capWidth = viewModel.estimatedCapsuleWidth + 24
        let capsuleRect = CGRect(
            x: capCenterScreenX - capWidth / 2.0,
            y: frame.maxY - 114,
            width: capWidth,
            height: 120
        )

        let calloutRect: CGRect
        if viewModel.activeCalloutPlan != nil {
            calloutRect = CGRect(
                x: capCenterScreenX - 188,
                y: frame.maxY - 320,
                width: 376,
                height: 224
            )
        } else {
            calloutRect = .zero
        }

        let insidePanelUI = capsuleRect.contains(mouse) || calloutRect.contains(mouse)
        let insideAny = isOverButton || insidePanelUI
        panel.ignoresMouseEvents = !insidePanelUI

        if insideAny {
            collapseTimer?.invalidate()
            collapseTimer = nil
            pendingOrderOutWorkItem?.cancel()
            if !viewModel.isHoveringHUD {
                viewModel.setHoveredHUD(true)
            }
        } else if !viewModel.isDockPinned {
            if collapseTimer == nil {
                collapseTimer = Timer.scheduledTimer(withTimeInterval: 1.25, repeats: false) { [weak self] _ in
                    Task { @MainActor in
                        self?.collapseTimer = nil
                        self?.collapseAndHideToMenuBar()
                    }
                }
            }
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "EdgeAISubHUD")
        appMenu.addItem(withTitle: "Показать / Закрепить виджет", action: #selector(menuToggleCapsule), keyEquivalent: "d")
        appMenu.addItem(withTitle: "Настройки: выбрать нейросети...", action: #selector(menuOpenCatalog), keyEquivalent: ",")
        appMenu.addItem(withTitle: "Живые API...", action: #selector(menuOpenLiveApis), keyEquivalent: "2")
        appMenu.addItem(withTitle: "Настройка через агента...", action: #selector(menuOpenAgent), keyEquivalent: "3")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Синхронизировать живые API", action: #selector(menuSyncApis), keyEquivalent: "r")
        appMenu.addItem(withTitle: "Закрыть окно настроек", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Выйти", action: #selector(menuQuit), keyEquivalent: "q")
        for item in appMenu.items where item.target == nil && item.action != #selector(NSWindow.performClose(_:)) {
            item.target = self
        }
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Правка")
        editMenu.addItem(withTitle: "Отменить", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Вырезать", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Копировать", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Вставить", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Выделить всё", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func menuToggleCapsule() {
        if viewModel.isDockPinned && viewModel.isDockExpanded {
            collapseAndHideToMenuBar()
        } else {
            presentPinnedFromMenuBar()
        }
    }

    @objc private func menuOpenCatalog() {
        openSettingsWindow(tab: .catalog)
    }

    @objc private func menuOpenLiveApis() {
        openSettingsWindow(tab: .liveApis)
    }

    @objc private func menuOpenAgent() {
        openSettingsWindow(tab: .agentSetup)
    }

    @objc private func menuSyncApis() {
        viewModel.syncAllLiveAPIs()
    }

    @objc private func menuScanTelemetry() {
        viewModel.rescanLocalTelemetryAsync()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }
}
