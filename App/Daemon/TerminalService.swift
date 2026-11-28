import AppKit
import Foundation

/// Sends a folder to the chosen application's macOS Services implementation.
@MainActor struct TerminalService {
    private let perform: @MainActor (String, URL) -> Bool

    /// Supports an injected performer so tests never open a terminal.
    init(perform: @escaping @MainActor (String, URL) -> Bool = TerminalService.performSystemService) {
        self.perform = perform
    }

    /// Chooses the requested service and reports an unavailable or rejected service.
    func open(_ mode: TerminalMode, directory: URL, application: TerminalApplication) throws {
        try application.validate()
        let name = mode == .window ? application.windowService : application.tabService
        guard perform(name, directory) else {
            throw AlrightError(message: "The \(application.name) service ‘\(name)’ is unavailable. Check the app and its Services settings, or choose another terminal in Alright.")
        }
    }

    /// Places the exact path on a temporary pasteboard without modifying the clipboard.
    static func pasteboard(for directory: URL) -> NSPasteboard {
        let pasteboard = NSPasteboard.withUniqueName()
        let filenames = NSPasteboard.PasteboardType("NSFilenamesPboardType")
        pasteboard.declareTypes([.fileURL, filenames, .string], owner: nil)
        let folder = URL(fileURLWithPath: directory.path, isDirectory: true)
        pasteboard.setString(directory.path, forType: .string)
        pasteboard.setPropertyList([directory.path], forType: filenames)
        // Legacy filename conversion can overwrite a file URL and drop its
        // directory marker, so publish the explicitly typed URL last.
        pasteboard.setString(folder.absoluteString, forType: .fileURL)
        return pasteboard
    }

    /// Calls the selected service without creating a shell command or injecting keystrokes.
    private static func performSystemService(_ name: String, _ directory: URL) -> Bool {
        let pasteboard = pasteboard(for: directory)
        defer { pasteboard.releaseGlobally() }
        return NSPerformService(name, pasteboard)
    }
}
