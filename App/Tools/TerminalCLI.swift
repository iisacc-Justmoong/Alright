import Foundation

/// A parsed noninteractive terminal request.
struct TerminalInvocation {
    let mode: TerminalMode
    let path: String
}

/// Gives agents the same background terminal actions as the Finder menu.
enum TerminalCLI {
    /// Accepts one absolute-path argument for each supported action.
    static func parse(_ arguments: [String]) -> TerminalInvocation? {
        guard arguments.count == 3 else { return nil }
        let mode: TerminalMode
        switch arguments[1] {
        case "terminal-window": mode = .window
        case "terminal-tab": mode = .tab
        default: return nil
        }
        return TerminalInvocation(mode: mode, path: arguments[2])
    }

    /// Enqueues a request, waits for the worker response, and returns a process status.
    static func run(_ invocation: TerminalInvocation) -> Int32 {
        do {
            let store = try FolderStore.shared()
            let request = try store.enqueueTerminal(path: invocation.path, mode: invocation.mode)
            let reply = TerminalCLIReply()
            WorkerRequest { reply.complete($0) }.start(request)
            guard reply.wait() else {
                writeError("The Alright background service did not respond in time.")
                return 1
            }
            if let error = reply.error {
                writeError(error)
                return 1
            }
            print("{\"status\":\"ok\"}")
            return 0
        } catch {
            writeError(error.localizedDescription)
            return 1
        }
    }

    /// Writes an error without initializing the settings window.
    private static func writeError(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}

/// Protects the XPC callback's result while the CLI waits on another thread.
private final class TerminalCLIReply: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var storedError: String?

    /// Saves the one terminal reply and wakes the waiting command.
    func complete(_ error: String?) {
        lock.lock(); storedError = error; lock.unlock()
        semaphore.signal()
    }

    /// Bounds a command invocation if the service stops responding.
    func wait() -> Bool { semaphore.wait(timeout: .now() + 30) == .success }

    /// Reads the worker's error after completion.
    var error: String? { lock.lock(); defer { lock.unlock() }; return storedError }
}
