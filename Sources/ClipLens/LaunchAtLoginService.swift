import Foundation
import ServiceManagement

/// Launch-at-login via `SMAppService`, the modern replacement for
/// login items. No helper apps, no shell scripts, no admin rights.
public final class LaunchAtLoginService: Sendable {

    public init() {}

    public var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    public func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}
