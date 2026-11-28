import AppKit
import Foundation

extension Tests {
    /// Verifies the terminal selection, request and service boundaries without opening a terminal.
    @MainActor static func testTerminal(_ root: URL) async throws {
        func service(_ message: String, _ title: String, userData: String? = nil) -> [String: Any] {
            var value: [String: Any] = ["NSMessage": message, "NSMenuItem": ["default": title],
                "NSRequiredContext": ["NSTextContent": "FilePath"],
                "NSSendTypes": ["public.plain-text", "NSFilenamesPboardType"]]
            if let userData { value["NSUserData"] = userData }
            return value
        }
        let cmuxInfo: [String: Any] = ["CFBundleIdentifier": "com.cmuxterm.app", "CFBundleName": "cmux",
            "CFBundlePackageType": "APPL", "NSServices": [
                service("openWindow", "New cmux Window Here"),
                service("openTab", "New cmux Workspace Here")]]
        let cmux = try TerminalApplication.fromInfo(cmuxInfo)
        try check(cmux.name == "cmux" && cmux.windowService == "New cmux Window Here" &&
                  cmux.tabService == "New cmux Workspace Here", "compatible application services")
        let terminalInfo: [String: Any] = ["CFBundleIdentifier": "com.apple.Terminal", "CFBundleName": "Terminal",
            "CFBundlePackageType": "APPL", "NSServices": [
                service("newTerminalAtFolder", "New Terminal at Folder"),
                service("newTerminalAtFolder", "New Terminal Tab at Folder", userData: "New Tab")]]
        try check(try TerminalApplication.fromInfo(terminalInfo) == .systemDefault, "built-in Terminal services")
        for identifier in ["com.apple.Terminal", "com.cmuxterm.app"] {
            if let bundleURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) {
                let installed = try TerminalApplication.fromBundle(bundleURL)
                try check(installed.bundleIdentifier == identifier, "installed application's folder-service metadata")
            }
        }
        var unsupported = cmuxInfo
        unsupported["NSServices"] = [service("openWindow", "Only Window")]
        try rejects("terminal without both services") { _ = try TerminalApplication.fromInfo(unsupported) }
        unsupported["NSServices"] = [service("openWindow", "One"), service("openWindow", "Two"), service("openTab", "Tab")]
        try rejects("ambiguous terminal services") { _ = try TerminalApplication.fromInfo(unsupported) }
        unsupported["NSServices"] = [service("openWindow", "Window"), ["NSMessage": "openTab", "NSMenuItem": ["default": "Tab"]]]
        try rejects("service without a file-path contract") { _ = try TerminalApplication.fromInfo(unsupported) }

        let preferences = TerminalPreferences(directory: root)
        try check(try preferences.load() == .systemDefault, "default terminal")
        try preferences.save(cmux)
        try check(try TerminalPreferences(directory: root).load() == cmux, "terminal choice persists across instances")
        try Data("not a preference".utf8).write(to: root.appendingPathComponent("terminal.plist"))
        try rejects("corrupt terminal preference") { _ = try preferences.load() }

        let target = root.appendingPathComponent("한글 ' $(not-a-command) \" path", isDirectory: true)
        let store = FolderStore(directory: root)
        for mode in [TerminalMode.window, .tab] {
            let url = try store.enqueueTerminal(path: target.path, mode: mode)
            try rejects("terminal request as document") { _ = try store.claim(url) }
            let request = try store.claimTerminal(url)
            try check(request.path == target.path && request.mode == mode, "terminal target and mode survive the queue")
            try rejects("terminal request replay") { _ = try store.claimTerminal(url) }
            store.finishTerminal(request)
        }
        for path in ["relative/path", "/a/../escape", "/a/./b", "/bad\0path"] {
            try rejects("invalid terminal target") { _ = try store.enqueueTerminal(path: path, mode: .tab) }
        }
        let expiredID = UUID().uuidString
        let expired = TerminalRequest(id: expiredID, path: target.path, created: Date(timeIntervalSinceNow: -301), mode: .tab)
        try PropertyListEncoder().encode(expired).write(to: root.appendingPathComponent(expiredID + ".request"))
        try rejects("expired terminal request") { _ = try store.claimTerminal(URL(string: "alright://open-terminal/" + expiredID)!) }

        var calls: [(String, URL)] = []
        let launcher = TerminalService { name, folder in calls.append((name, folder)); return true }
        try launcher.open(.window, directory: target, application: cmux)
        try launcher.open(.tab, directory: target, application: cmux)
        try check(calls.map(\.0) == [cmux.windowService, cmux.tabService] && calls.allSatisfy { $0.1.path == target.path },
                  "services receive the exact clicked path without shell interpolation")
        try rejects("unavailable terminal service") {
            try TerminalService { _, _ in false }.open(.tab, directory: target, application: cmux)
        }
        let pasteboard = TerminalService.pasteboard(for: target)
        defer { pasteboard.releaseGlobally() }
        try check(pasteboard.name != NSPasteboard.general.name && pasteboard.string(forType: .string) == target.path,
                  "a private pasteboard preserves the path")
        try check((pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String]) == [target.path],
                  "file-list representation preserves the exact path")
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        try check(urls?.first?.path == target.path && urls?.first?.hasDirectoryPath == true,
                  "typed file URL preserves directory identity")

        try check(TerminalCLI.parse(["Alright", "terminal-window", target.path])?.mode == .window, "window CLI")
        try check(TerminalCLI.parse(["Alright", "terminal-tab", target.path])?.mode == .tab, "tab CLI")
        try check(TerminalCLI.parse(["Alright", "terminal-tab"]) == nil, "CLI needs a target path")
        try await testTerminalWorker()
    }

    /// Checks terminal requests are delivered by the XPC worker without launching another app.
    @MainActor static func testTerminalWorker() async throws {
        @MainActor final class Probe { var urls: [URL] = []; var completed = 0; var error: String? }
        let probe = Probe()
        let worker = DocumentWorker(terminalOperation: { url in probe.urls.append(url) })
        let url = URL(string: "alright://open-terminal/" + UUID().uuidString)!
        worker.openTerminal(url) { error in Task { @MainActor in probe.completed += 1; probe.error = error } }
        for _ in 0..<100 where probe.completed == 0 { try await Task.sleep(for: .milliseconds(10)) }
        try check(probe.completed == 1 && probe.urls == [url] && probe.error == nil, "terminal XPC request")
    }
}
