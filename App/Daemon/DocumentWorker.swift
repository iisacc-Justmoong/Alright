import AppKit
import Darwin
import Foundation

/// Handles requests in a user-session process independent of the settings app.
@MainActor final class DocumentWorker: NSObject, AlrightWorkerProtocol {
    private var previous: Task<Void, Never>?
    private let operation: (@MainActor (URL) async throws -> Void)?
    private let terminalOperation: (@MainActor (URL) throws -> Void)?

    /// The optional operation supports deterministic testing without a user session.
    init(operation: (@MainActor (URL) async throws -> Void)? = nil,
         terminalOperation: (@MainActor (URL) throws -> Void)? = nil) {
        self.operation = operation
        self.terminalOperation = terminalOperation
        super.init()
    }

    /// Claims a terminal request and calls the configured folder service on the main actor.
    nonisolated func openTerminal(_ requestURL: URL, reply: @escaping @Sendable (String?) -> Void) {
        Task { @MainActor in
            do {
                if let operation = self.terminalOperation { try operation(requestURL) }
                else { try self.processTerminal(requestURL) }
                reply(nil)
            } catch {
                reply(error.localizedDescription)
            }
        }
    }

    /// Uses the one-time request and current shared preference for a terminal action.
    private func processTerminal(_ requestURL: URL) throws {
        let store = try FolderStore.shared()
        let request = try store.claimTerminal(requestURL)
        defer { store.finishTerminal(request) }
        let terminal = try TerminalPreferences.shared().load()
        try TerminalService().open(request.mode, directory: URL(fileURLWithPath: request.path, isDirectory: true), application: terminal)
    }

    /// A login-triggered ping starts the on-demand agent without creating a file.
    nonisolated func ping(reply: @escaping @Sendable () -> Void) { reply() }

    /// Serializes create-and-select operations so Finder selection stays coherent.
    nonisolated func createDocument(_ requestURL: URL, reply: @escaping @Sendable (String?) -> Void) {
        Task { @MainActor in
            let prior = self.previous
            self.previous = Task { @MainActor in
                await prior?.value
                do {
                    if let operation = self.operation { try await operation(requestURL) }
                    else { try await self.process(requestURL) }
                    reply(nil)
                } catch DocumentServiceError.accessCancelled {
                    reply(nil)
                } catch {
                    reply(error.localizedDescription)
                }
            }
        }
    }

    /// Finds the process image even when launchd supplies a relative argument zero.
    nonisolated static func executableURL() throws -> URL {
        // Darwin defines PROC_PIDPATHINFO_MAXSIZE as four MAXPATHLENs; Swift
        // cannot import the compound C macro directly.
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(getpid(), &path, UInt32(path.count))
        guard length > 0 else { throw AlrightError(message: "Could not locate the Alright background service.") }
        return path.withUnsafeBufferPointer {
            URL(fileURLWithFileSystemRepresentation: $0.baseAddress!, isDirectory: false, relativeTo: nil)
        }.resolvingSymlinksInPath().standardizedFileURL
    }

    /// Resolves and creates the document, then starts or offers Finder renaming.
    private func process(_ requestURL: URL) async throws {
        let store = try FolderStore.shared()
        let executable = try Self.executableURL()
        let templates = executable.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/DocumentTemplates", isDirectory: true)
        let document = try DocumentService(templates: templates, store: store).create(requestURL: requestURL) { target in
            try self.authorize(target, store: store)
        }
        if !BuildConfiguration.appStore && FinderRenamer.isEnabled {
            do { try await FinderRenamer().begin(document) }
            catch { NSWorkspace.shared.activateFileViewerSelecting([document]) }
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([document])
        }
    }

    /// Requests access to the clicked folder or a user-selected ancestor.
    private func authorize(_ target: URL, store: FolderStore) throws -> GrantedFolder? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = target
        panel.prompt = "Allow Folder"
        panel.message = "Allow Alright to create the document in this folder or select a parent folder."
        NSApp.activate()
        guard panel.runModal() == .OK, let selected = panel.url else { return nil }
        defer { selected.stopAccessingSecurityScopedResource() }
        let canonical = selected.resolvingSymlinksInPath().standardizedFileURL
        guard FolderStore.contains(root: canonical.path, path: target.path) else {
            throw AlrightError(message: "Choose the target folder or one of its parent folders.")
        }
        return try store.add(selected, refresh: true)
    }
}

/// Exposes the worker over the App Group's launchd-managed Mach service.
final class WorkerListener: NSObject, NSXPCListenerDelegate {
    let worker: DocumentWorker

    /// Retains one serialized worker for all client connections.
    @MainActor override init() { worker = DocumentWorker(); super.init() }

    /// Exports the request protocol to a newly accepted XPC client.
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: AlrightWorkerProtocol.self)
        connection.exportedObject = worker
        connection.resume()
        return true
    }
}
