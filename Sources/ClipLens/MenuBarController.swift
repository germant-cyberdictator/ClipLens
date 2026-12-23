import Foundation
import AppKit
import ClipLensCore

/// The menu-bar status item and its menu. ClipLens has no Dock icon
/// and no main window; this menu is the entire visible interface
/// besides the selection overlay and the confirmation pill.
@MainActor
public final class MenuBarController: NSObject, NSMenuDelegate {

    private let coordinator: AppCoordinator
    private let statusItem: NSStatusItem
    private let shortcutItem = NSMenuItem()
    private let lastResult = NSMenuItem()
    private var languageMenu: NSMenu?
    private var outputModeMenu: NSMenu?

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        configureStatusItem()
    }

    private func configureStatusItem() {
        statusItem.button?.image = NSImage(
            systemSymbolName: "text.viewfinder",
            accessibilityDescription: "ClipLens"
        )?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 16, weight: .medium))
        statusItem.button?.toolTip = "ClipLens — capture text from anywhere"
        statusItem.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        lastResult.isEnabled = false
        lastResult.title = coordinator.lastStatus
        menu.addItem(lastResult)
        menu.addItem(.separator())

        let captureText = NSMenuItem(title: "Capture Text", action: #selector(captureText), keyEquivalent: "")
        captureText.image = NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: nil)
        menu.addItem(captureText)

        shortcutItem.title = "Change Shortcut…"
        shortcutItem.action = #selector(changeShortcut)
        menu.addItem(shortcutItem)

        let captureCode = NSMenuItem(title: "Capture Code", action: #selector(captureCode), keyEquivalent: "")
        captureCode.image = NSImage(systemSymbolName: "chevron.left.forwardslash.chevron.right", accessibilityDescription: nil)
        menu.addItem(captureCode)

        menu.addItem(.separator())

        // Language submenu — rebuilt on each open so it reflects the
        // installed Vision revision's supported set.
        let languageItem = NSMenuItem(title: "Recognition Language", action: nil, keyEquivalent: "")
        languageItem.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        let languageMenu = NSMenu(title: "Recognition Language")
        languageItem.submenu = languageMenu
        menu.addItem(languageItem)
        self.languageMenu = languageMenu

        // Output mode submenu.
        let modeItem = NSMenuItem(title: "Output Mode", action: nil, keyEquivalent: "")
        modeItem.image = NSImage(systemSymbolName: "text.justify", accessibilityDescription: nil)
        let modeMenu = NSMenu(title: "Output Mode")
        modeItem.submenu = modeMenu
        menu.addItem(modeItem)
        self.outputModeMenu = modeMenu

        menu.addItem(.separator())

        let launchItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(launchItem)

        menu.addItem(.separator())

        menu.addItem(NSMenuItem(title: "Test OCR…", action: #selector(testOCR), keyEquivalent: ""))
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        menu.addItem(settingsItem)

        let aboutItem = NSMenuItem(title: "About ClipLens", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit ClipLens", action: #selector(quit), keyEquivalent: "q")
        quitItem.image = NSImage(systemSymbolName: "xmark.circle", accessibilityDescription: nil)
        menu.addItem(quitItem)

        for item in menu.items where item.action != nil { item.target = self }
        return menu
    }

    // MARK: - Menu refresh

    /// Rebuild the language and output-mode submenus from the
    /// coordinator's current state. Called when the menu opens.
    public func menuNeedsUpdate(_ menu: NSMenu) { refreshMenu() }

    public func refreshMenu() {
        lastResult.title = coordinator.lastStatus
        shortcutItem.title = "Change Shortcut…   " + (coordinator.shortcutActive ? coordinator.shortcutName : "Unavailable")
        coordinator.refreshMenuState()
        if let languageMenu {
            languageMenu.removeAllItems()
            for language in coordinator.availableRecognitionLanguages {
                let item = NSMenuItem(
                    title: language.displayName,
                    action: #selector(selectLanguage(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = language.rawValue
                item.state = language == coordinator.currentLanguage ? .on : .off
                languageMenu.addItem(item)
            }
        }
        if let outputModeMenu {
            outputModeMenu.removeAllItems()
            for mode in OutputMode.allCases {
                let item = NSMenuItem(
                    title: mode.displayName,
                    action: #selector(selectOutputMode(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = mode.rawValue
                item.state = mode == coordinator.currentOutputMode ? .on : .off
                outputModeMenu.addItem(item)
            }
        }
        if let launchItem = statusItem.menu?.items.first(where: { $0.title == "Launch at Login" }) {
            launchItem.state = coordinator.launchAtLoginEnabled ? .on : .off
        }
    }

    // MARK: - Actions

    @objc private func changeShortcut() {
        DispatchQueue.main.async { [weak self] in self?.coordinator.changeShortcut() }
    }
    @objc private func testOCR() { coordinator.testOCR() }
    @objc private func captureText() { coordinator.captureText() }
    @objc private func captureCode() { coordinator.captureCode() }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let language = RecognitionLanguage(rawValue: raw) else { return }
        coordinator.selectLanguage(language)
        refreshMenu()
    }

    @objc private func selectOutputMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = OutputMode(rawValue: raw) else { return }
        coordinator.selectOutputMode(mode)
        refreshMenu()
    }

    @objc private func toggleLaunchAtLogin() { coordinator.toggleLaunchAtLogin() }
    @objc private func openSettings() { coordinator.openSettings() }
    @objc private func showAbout() { coordinator.showAbout() }
    @objc private func quit() { coordinator.quit() }
}
