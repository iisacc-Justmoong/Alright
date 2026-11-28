import Foundation

/// The Finder extension sends only an opaque, one-time request URL to the agent.
@objc(AlrightWorkerProtocol) protocol AlrightWorkerProtocol {
    /// Claims one stored request and replies with a failure message, if any.
    func createDocument(_ requestURL: URL, reply: @escaping @Sendable (String?) -> Void)
    /// Claims one terminal request and reports service failures to the caller.
    func openTerminal(_ requestURL: URL, reply: @escaping @Sendable (String?) -> Void)
    /// Confirms that launchd has started the worker without creating a file.
    func ping(reply: @escaping @Sendable () -> Void)
}
