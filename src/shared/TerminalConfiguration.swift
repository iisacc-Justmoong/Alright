import Foundation

/// Distinguishes the two directory-opening actions offered by Finder and the CLI.
enum TerminalMode: String, Codable, Sendable {
    case window, tab
}

/// Records a selected application's file-path services without storing executable commands.
struct TerminalApplication: Codable, Equatable, Sendable {
    let name: String
    let bundleIdentifier: String
    let windowService: String
    let tabService: String

    /// Uses the operating system's built-in terminal until another app is chosen.
    static let systemDefault = TerminalApplication(name: "Terminal", bundleIdentifier: "com.apple.Terminal",
        windowService: "New Terminal at Folder", tabService: "New Terminal Tab at Folder")

    /// Finds a supported pair of folder services in an application's declared metadata.
    static func fromInfo(_ info: [String: Any]) throws -> TerminalApplication {
        guard info["CFBundlePackageType"] as? String == "APPL",
              let identifier = info["CFBundleIdentifier"] as? String,
              let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String),
              let services = info["NSServices"] as? [[String: Any]] else {
            throw AlrightError(message: "Choose a terminal application that provides folder services.")
        }
        var names: [TerminalMode: String] = [:]
        for service in services {
            guard let context = service["NSRequiredContext"] as? [String: Any],
                  context["NSTextContent"] as? String == "FilePath",
                  let types = service["NSSendTypes"] as? [String],
                  !Set(types).isDisjoint(with: ["public.plain-text", "NSFilenamesPboardType"]),
                  let message = service["NSMessage"] as? String,
                  let menu = service["NSMenuItem"] as? [String: String], let title = menu["default"] else { continue }
            let mode: TerminalMode?
            switch message {
            case "openWindow": mode = .window
            case "openTab": mode = .tab
            case "newTerminalAtFolder":
                if service["NSUserData"] == nil { mode = .window }
                else if service["NSUserData"] as? String == "New Tab" { mode = .tab }
                else { mode = nil }
            default: mode = nil
            }
            guard let mode else { continue }
            guard names[mode] == nil else {
                throw AlrightError(message: "This application declares ambiguous folder services.")
            }
            names[mode] = title
        }
        guard let window = names[.window], let tab = names[.tab] else {
            throw AlrightError(message: "This application must provide both window and tab folder services.")
        }
        let result = TerminalApplication(name: name, bundleIdentifier: identifier, windowService: window, tabService: tab)
        try result.validate()
        return result
    }

    /// Reads app metadata while the selection's security scope is active.
    static func fromBundle(_ url: URL) throws -> TerminalApplication {
        guard url.isFileURL, url.pathExtension.lowercased() == "app",
              let info = Bundle(url: url)?.infoDictionary else {
            throw AlrightError(message: "Choose a valid terminal application.")
        }
        return try fromInfo(info)
    }

    /// Rejects corrupt or incomplete preferences before a service is invoked.
    func validate() throws {
        for value in [name, bundleIdentifier, windowService, tabService] {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  value.rangeOfCharacter(from: .controlCharacters) == nil else {
                throw AlrightError(message: "The saved terminal application is invalid. Choose it again in Alright.")
            }
        }
        guard windowService != tabService else {
            throw AlrightError(message: "The terminal's window and tab services must be different.")
        }
    }
}

/// Shares the chosen terminal between the settings app and background worker.
struct TerminalPreferences {
    let directory: URL
    private var file: URL { directory.appendingPathComponent("terminal.plist") }

    /// Resolves the signed app group's shared preferences directory.
    static func shared() throws -> TerminalPreferences {
        guard let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: BuildConfiguration.appGroup) else {
            throw AlrightError(message: "Shared storage is unavailable. Check app signing and the App Group.")
        }
        return TerminalPreferences(directory: directory)
    }

    /// Returns the saved valid application or the built-in default when unset.
    func load() throws -> TerminalApplication {
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return .systemDefault }
        let application = try PropertyListDecoder().decode(TerminalApplication.self, from: data)
        try application.validate()
        return application
    }

    /// Atomically publishes a validated choice for the background worker.
    func save(_ application: TerminalApplication) throws {
        try application.validate()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(application).write(to: file, options: .atomic)
    }
}

/// Carries a one-time Finder or CLI request to open a terminal at a path.
struct TerminalRequest: Codable {
    let id: String
    let path: String
    let created: Date
    let mode: TerminalMode
    let version: Int

    /// Uses a versioned payload to permit future request formats.
    init(id: String, path: String, created: Date, mode: TerminalMode, version: Int = 1) {
        self.id = id; self.path = path; self.created = created; self.mode = mode; self.version = version
    }
}
