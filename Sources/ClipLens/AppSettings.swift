import ClipLensCore
import Combine
import Foundation

/// The settings in use. Every change is saved at once.
@MainActor
final class AppSettings: ObservableObject {
    @Published var values: ClipLensSettings {
        didSet { if values != oldValue { repository.save(values) } }
    }
    let isFirstLaunch: Bool

    private let repository: SettingsRepository

    init(store: SettingsStore = UserDefaults.standard) {
        repository = SettingsRepository(store: store)
        values = repository.load()
        isFirstLaunch = repository.isFirstLaunch()
    }
}
