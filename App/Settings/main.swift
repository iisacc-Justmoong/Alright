import Darwin
import Foundation
import SwiftUI

/// Runs noninteractive commands before creating any SwiftUI scene.
@main struct AlrightEntry {
    /// Preserves the existing CLI and otherwise starts the settings application.
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        if arguments.count == 2 && AlrightServiceControlBridge.recognizes(arguments[1]) {
            exit(AlrightServiceControlBridge.run(arguments[1]))
        }
        if let invocation = TerminalCLI.parse(arguments) { exit(TerminalCLI.run(invocation)) }
        if arguments.count > 1 && !arguments[1].hasPrefix("-psn_") {
            let usage = "Usage: Alright [status|register-worker|unregister-worker|enable-login|disable-login|terminal-window <path>|terminal-tab <path>]\n"
            FileHandle.standardError.write(Data(usage.utf8))
            exit(2)
        }
        SettingsApplication.main()
    }
}
