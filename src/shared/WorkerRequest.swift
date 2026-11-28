import Foundation

/// Keeps an XPC request alive until the background worker replies or fails.
final class WorkerRequest: @unchecked Sendable {
    private let connection = NSXPCConnection(machServiceName: BuildConfiguration.appGroup + ".worker", options: [])
    private let lock = NSLock()
    private var finished = false
    private let completion: @Sendable (String?) -> Void

    /// Reports one success or error to the originating Finder or CLI caller.
    init(completion: @escaping @Sendable (String?) -> Void) { self.completion = completion }

    /// Routes an opaque request to the appropriate worker operation.
    func start(_ request: URL) {
        connection.remoteObjectInterface = NSXPCInterface(with: AlrightWorkerProtocol.self)
        connection.activate()
        guard let worker = connection.remoteObjectProxyWithErrorHandler({ error in
            self.finish("The Alright background service is unavailable. Open Alright once and check Login Items & Extensions. " + error.localizedDescription)
        }) as? AlrightWorkerProtocol else {
            finish("The Alright background service is unavailable.")
            return
        }
        let reply: @Sendable (String?) -> Void = { self.finish($0) }
        if request.host == "open-terminal" { worker.openTerminal(request, reply: reply) }
        else { worker.createDocument(request, reply: reply) }
    }

    /// Completes and invalidates only once if a reply and failure race.
    private func finish(_ message: String?) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        lock.unlock()
        connection.invalidate()
        completion(message)
    }
}
