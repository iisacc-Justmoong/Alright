import AppKit
import Foundation

/// Launchd either hosts the worker or sends a one-shot login wake request.
@main struct AlrightDaemon {
    /// Runs the optional login wake request or the persistent XPC listener.
    @MainActor static func main() {
        let serviceName = BuildConfiguration.appGroup + ".worker"
        if CommandLine.arguments.contains("--login") {
            let done = DispatchSemaphore(value: 0)
            let connection = NSXPCConnection(machServiceName: serviceName, options: [])
            connection.remoteObjectInterface = NSXPCInterface(with: AlrightWorkerProtocol.self)
            connection.resume()
            let proxy = connection.remoteObjectProxyWithErrorHandler { error in
                NSLog("Alright login wake failed: %@", error.localizedDescription)
                done.signal()
            } as? AlrightWorkerProtocol
            guard let proxy else { return }
            proxy.ping { done.signal() }
            _ = done.wait(timeout: .now() + 10)
            connection.invalidate()
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = WorkerListener()
        let listener = NSXPCListener(machServiceName: serviceName)
        listener.delegate = delegate
        listener.resume()
        withExtendedLifetime((listener, delegate)) { app.run() }
    }
}
