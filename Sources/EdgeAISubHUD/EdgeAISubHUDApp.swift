import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var viewModel: HUDViewModel?
    private var controller: DockHUDPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Pure top Menu Bar utility (no icon in the bottom Dock)
        NSApp.setActivationPolicy(.accessory)

        let vm = HUDViewModel()
        let panelController = DockHUDPanelController(viewModel: vm)
        self.viewModel = vm
        self.controller = panelController

        panelController.handleInitialLaunch()
    }
}

@main
enum EdgeAISubHUDMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
