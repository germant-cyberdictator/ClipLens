import AppKit
import Carbon
import ClipLensCore
import os

/// The icon in the menu bar and its menu.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let coordinator: AppCoordinator
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: "ClipLens")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 16, weight: .medium))
        statusItem.button?.toolTip = "ClipLens"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// Builds the menu each time it opens, so it always shows the current state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        // People often come here because the shortcut did nothing. In that case
        // the log shows no key press before this line. Password fields turn
        // secure input on, and some apps forget to turn it off again.
        diagnostics.notice("Menu opened, secure input: \(IsSecureEventInputEnabled(), privacy: .public)")
        coordinator.refresh()
        menu.removeAllItems()

        menu.addItem(NSMenuItem(title: coordinator.status, action: nil, keyEquivalent: ""))
        if let failure = coordinator.shortcuts.failure { menu.addItem(warning(failure)) }
        if !coordinator.isPermitted { menu.addItem(warning("Screen Recording access is off.")) }
        menu.addItem(.separator())

        menu.addItem(capture("Capture Text", symbol: "text.viewfinder", action: .captureText))
        menu.addItem(capture("Capture Code", symbol: "chevron.left.forwardslash.chevron.right", action: .captureCode))
        menu.addItem(.separator())

        menu.addItem(submenu("Recognition Language", symbol: "globe", options: coordinator.languages,
                             chosen: coordinator.language, name: \.displayName) { [coordinator] in
            coordinator.language = $0
        })
        menu.addItem(submenu("Output Mode", symbol: "text.justify", options: OutputMode.allCases,
                             chosen: coordinator.settings.values.outputMode, name: \.displayName) { [coordinator] in
            coordinator.settings.values.outputMode = $0
        })
        menu.addItem(.separator())

        menu.addItem(ActionMenuItem("Launch at Login", symbol: "power", isOn: coordinator.launchesAtLogin) {
            [coordinator] in coordinator.launchesAtLogin.toggle()
        })
        menu.addItem(ActionMenuItem("Change Shortcut…", symbol: "keyboard") { [coordinator] in
            coordinator.showSettings(recording: .captureText)
        })
        menu.addItem(ActionMenuItem("Settings…", symbol: "gearshape", key: ",") { [coordinator] in
            coordinator.showSettings()
        })
        menu.addItem(.separator())

        menu.addItem(ActionMenuItem("About ClipLens", symbol: "info.circle") { [coordinator] in
            coordinator.showAbout()
        })
        menu.addItem(ActionMenuItem("Quit ClipLens", symbol: "xmark.circle", key: "q") { NSApp.terminate(nil) })
    }

    // MARK: - Items

    private func capture(_ title: String, symbol: String, action: HotKeyAction) -> NSMenuItem {
        let shortcut = coordinator.shortcuts[action]
        return ActionMenuItem(title, symbol: symbol, key: shortcut?.menuKey ?? "",
                              modifiers: shortcut?.modifiers.eventFlags ?? []) { [coordinator] in
            coordinator.perform(action)
        }
    }

    /// Says what is wrong. Clicking it opens the place to fix it.
    private func warning(_ message: String) -> NSMenuItem {
        ActionMenuItem(message, symbol: "exclamationmark.triangle") { [coordinator] in coordinator.showSettings() }
    }

    private func submenu<Option: Equatable>(
        _ title: String, symbol: String, options: [Option], chosen: Option,
        name: (Option) -> String, choose: @escaping @MainActor (Option) -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        let menu = NSMenu()
        for option in options {
            menu.addItem(ActionMenuItem(name(option), isOn: option == chosen) { choose(option) })
        }
        item.submenu = menu
        return item
    }
}
