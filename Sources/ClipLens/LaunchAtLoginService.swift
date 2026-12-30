import ServiceManagement

/// Opening ClipLens at login.
///
/// macOS keeps this setting and the user can change it in System Settings, so
/// ClipLens always asks for the current state and never stores its own copy.
enum LaunchAtLoginService {

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// The user has to allow it in System Settings before it takes effect.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func setEnabled(_ isEnabled: Bool) throws {
        if isEnabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
