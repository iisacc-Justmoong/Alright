import Combine
import Foundation

/// Supplies login state to the presentation layer without exposing its implementation.
@MainActor protocol SettingsStateProviding: AnyObject {
    /// Returns the current system-confirmed or pending login preference.
    var launchAtLogin: Bool { get }
    /// Receives subsequent changes and any deferred rejection rollback.
    var onLoginChanged: (@MainActor (Bool) -> Void)? { get set }
    /// Requests a new value from the underlying platform-backed setting.
    func changeLaunchAtLogin(_ enabled: Bool)
}

/// Allows the view model to select a terminal without owning a file dialog.
@MainActor protocol TerminalSelectionProviding: AnyObject {
    /// The currently saved terminal's display name.
    var selectedName: String { get }
    /// Validates and saves a user-selected application, returning its display name.
    func selectApplication(at url: URL) throws -> String
}

/// Adapts the observed login preference to SwiftUI bindings.
@MainActor final class SettingsPresentationModel: ObservableObject {
    @Published private(set) var launchAtLogin: Bool
    @Published private(set) var terminalName: String
    @Published var terminalSelectionError: String?
    private let state: any SettingsStateProviding
    private let terminalSelection: any TerminalSelectionProviding

    /// Captures the initial value and subscribes to later confirmations and rollbacks.
    init(state: any SettingsStateProviding, terminalSelection: any TerminalSelectionProviding) {
        self.state = state
        self.terminalSelection = terminalSelection
        launchAtLogin = state.launchAtLogin
        terminalName = terminalSelection.selectedName
        state.onLoginChanged = { [weak self] enabled in self?.launchAtLogin = enabled }
    }

    /// Sends a user selection to the underlying settings model.
    func changeLaunchAtLogin(_ enabled: Bool) { state.changeLaunchAtLogin(enabled) }

    /// Replaces the terminal only after its folder services have been validated and saved.
    func chooseTerminal(at url: URL) {
        do {
            terminalName = try terminalSelection.selectApplication(at: url)
            terminalSelectionError = nil
        } catch {
            terminalSelectionError = error.localizedDescription
        }
    }

    /// Reports a file-picker failure without altering the previous selection.
    func terminalPickerFailed(_ error: Error) { terminalSelectionError = error.localizedDescription }
}
