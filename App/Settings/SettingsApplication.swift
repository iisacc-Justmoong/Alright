import SwiftUI

/// Hosts one native settings window while the worker remains independent.
struct SettingsApplication: App {
    @StateObject private var model = SettingsPresentationModel(state: NativeSettingsState(), terminalSelection: NativeTerminalSelection())

    /// Keeps the compact window sized to its contents and prevents duplicate windows.
    var body: some Scene {
        Window("Alright", id: "settings") {
            SettingsView(model: model)
        }
        .windowResizability(.contentSize)
    }
}
