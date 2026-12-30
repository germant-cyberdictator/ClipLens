import AppKit

/// Starts ClipLens. It lives in the menu bar, without a Dock icon.
@main
@MainActor
final class ClipLensApp: NSObject, NSApplicationDelegate {
    private var coordinator: AppCoordinator?
    private var menuBar: MenuBarController?

    static func main() {
        let delegate = ClipLensApp()
        let app = NSApplication.shared
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        quitEarlierCopies()
        let coordinator = AppCoordinator()
        self.coordinator = coordinator
        menuBar = MenuBarController(coordinator: coordinator)
        NSApp.mainMenu = makeMainMenu(coordinator)
        coordinator.start()
    }

    /// Opening ClipLens again shows Settings. That helps when the menu bar is
    /// so full that macOS hides the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        coordinator?.showSettings()
        return false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    /// Two running copies would compete for the shortcut. The one opened last
    /// wins, so that an update takes over from the version it replaced.
    private func quitEarlierCopies() {
        guard let identifier = Bundle.main.bundleIdentifier else { return }
        let current = NSRunningApplication.current
        for copy in NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        where startOrder(copy) < startOrder(current) {
            copy.terminate()
            Task {
                try? await Task.sleep(for: .seconds(2))
                if !copy.isTerminated { copy.forceTerminate() }
            }
        }
    }

    private func startOrder(_ app: NSRunningApplication) -> (Date, pid_t) {
        (app.launchDate ?? .distantPast, app.processIdentifier)
    }

    /// Never visible without a Dock icon, but it gives the Settings window
    /// the usual keyboard shortcuts.
    private func makeMainMenu(_ coordinator: AppCoordinator) -> NSMenu {
        let submenu = NSMenu()
        submenu.addItem(ActionMenuItem("Settings…", key: ",") { coordinator.showSettings() })
        submenu.addItem(ActionMenuItem("Close", key: "w") { NSApp.keyWindow?.performClose(nil) })
        submenu.addItem(ActionMenuItem("Quit ClipLens", key: "q") { NSApp.terminate(nil) })
        let item = NSMenuItem()
        item.submenu = submenu
        let menu = NSMenu()
        menu.addItem(item)
        return menu
    }
}
