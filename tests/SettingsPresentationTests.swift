import Foundation

/// Reproduces successful, rejected, and externally updated login settings.
@MainActor final class FakeSettingsState: SettingsStateProviding {
    var launchAtLogin: Bool
    var onLoginChanged: (@MainActor (Bool) -> Void)?
    var acceptChanges = true
    var requests: [Bool] = []

    /// Starts from the registration state reported by the system.
    init(launchAtLogin: Bool) { self.launchAtLogin = launchAtLogin }

    /// Mimics the existing model's immediate update and deferred rejection.
    func changeLaunchAtLogin(_ enabled: Bool) {
        requests.append(enabled)
        onLoginChanged?(enabled)
        if acceptChanges { launchAtLogin = enabled }
    }

    /// Publishes the state subsequently confirmed by the system.
    func reconcile() { onLoginChanged?(launchAtLogin) }
}

/// Replaces the application picker and persistent terminal preference in tests.
@MainActor final class FakeTerminalSelection: TerminalSelectionProviding {
    var name = "Terminal"
    var reject = false
    var selectedName: String { name }

    /// Saves a new name or simulates an incompatible application.
    func selectApplication(at url: URL) throws -> String {
        if reject { throw NSError(domain: "Unsupported terminal", code: 1) }
        name = url.deletingPathExtension().lastPathComponent
        return name
    }
}

/// Tests the SwiftUI-facing model without starting the application or Finder.
@main struct SettingsPresentationTests {
    /// Throws even in optimized builds when an expected state is not observed.
    private static func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() { throw NSError(domain: message, code: 1) }
    }

    /// Checks initial state, user changes, and deferred registration failure.
    @MainActor static func main() throws {
        let state = FakeSettingsState(launchAtLogin: true)
        let terminal = FakeTerminalSelection()
        let model = SettingsPresentationModel(state: state, terminalSelection: terminal)
        try check(model.terminalName == "Terminal", "initial terminal")
        model.chooseTerminal(at: URL(fileURLWithPath: "/Applications/cmux.app"))
        try check(model.terminalName == "cmux" && model.terminalSelectionError == nil, "terminal choice")
        terminal.reject = true
        model.chooseTerminal(at: URL(fileURLWithPath: "/Applications/Unsupported.app"))
        try check(model.terminalName == "cmux" && model.terminalSelectionError != nil,
                  "incompatible terminal leaves the previous choice intact")
        try check(model.launchAtLogin, "initial system state")
        model.changeLaunchAtLogin(false)
        try check(!model.launchAtLogin && state.requests == [false], "accepted user change")
        state.acceptChanges = false
        model.changeLaunchAtLogin(true)
        try check(model.launchAtLogin, "pending change is observed")
        state.reconcile()
        try check(!model.launchAtLogin, "rejected change returns to the actual state")
        state.launchAtLogin = true
        state.reconcile()
        try check(model.launchAtLogin, "later state changes propagate to the view")
    }
}
