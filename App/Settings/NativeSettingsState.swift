import Foundation

/// Connects the SwiftUI presentation model to the existing iiSDK settings model.
@MainActor final class NativeSettingsState: SettingsStateProviding {
    private let bridge: AlrightSettingsBridge
    var onLoginChanged: (@MainActor (Bool) -> Void)?

    /// The bridge and its observable are created and used on the main thread.
    init() {
        bridge = AlrightSettingsBridge()
        bridge.changeHandler = { [weak self] enabled in
            // The C++ observable enforces its owner thread; all mutations originate
            // on the main actor, including the deferred registration rollback.
            MainActor.assumeIsolated { self?.onLoginChanged?(enabled) }
        }
    }

    /// Reads the current login state directly from the platform-backed model.
    var launchAtLogin: Bool { bridge.launchAtLogin }

    /// Applies a selection through the shared Service Management implementation.
    func changeLaunchAtLogin(_ enabled: Bool) { bridge.changeLaunchAtLogin(enabled) }
}
