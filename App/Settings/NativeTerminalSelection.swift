import Foundation

/// Validates a selected application and persists its folder services for the worker.
@MainActor final class NativeTerminalSelection: TerminalSelectionProviding {
    /// Shows the system default until the user has made a choice.
    var selectedName: String { (try? TerminalPreferences.shared().load().name) ?? "Unavailable" }

    /// Uses the file picker's security scope only while reading the app metadata.
    func selectApplication(at url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let application = try TerminalApplication.fromBundle(url)
        try TerminalPreferences.shared().save(application)
        return application.name
    }
}
