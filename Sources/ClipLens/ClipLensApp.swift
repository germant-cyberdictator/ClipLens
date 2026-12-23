import AppKit
import ClipLensCore

/// ClipLens entry point.
///
/// The app is a menu-bar-only agent: no Dock icon (LSUIElement),
/// no main window, no persistent recording. The coordinator owns
/// capture, OCR, and feedback; the menu-bar controller owns the
/// visible interface.
@main
final class ClipLensApp: NSObject, NSApplicationDelegate {

    private var coordinator: AppCoordinator?
    private var menuBarController: MenuBarController?

    static func main() {
        let app = NSApplication.shared
        let delegate = ClipLensApp()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let coordinator = AppCoordinator()
        self.coordinator = coordinator
        let menuBar = MenuBarController(coordinator: coordinator)
        self.menuBarController = menuBar

        // Refresh language / mode submenus each time the menu opens.
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                menuBar.refreshMenu()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false // menu-bar agent: stay alive with no windows
    }
}
