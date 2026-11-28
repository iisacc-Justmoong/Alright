import AppKit
import FinderSync

/// Captures the action associated with a Finder menu snapshot.
enum FinderMenuAction: Equatable {
    case document(DocumentKind, CanvasSize)
    case terminal(TerminalMode)
}

/// Retains the clicked directory while Finder transports a menu item's tag.
struct FinderMenuTarget {
    let path: String
    let action: FinderMenuAction
    var kind: DocumentKind? {
        if case .document(let kind, _) = action { return kind }
        return nil
    }
}

@objc(AlrightFinderSync)
final class AlrightFinderSync: FIFinderSync {
    private let store: FolderStore?
    private var targets: [Int: FinderMenuTarget] = [:]
    private var nextTag = 0

    override init() {
        store = try? FolderStore.shared()
        super.init()
        reloadMonitoredDirectories()
        let notifications = NSWorkspace.shared.notificationCenter
        notifications.addObserver(self, selector: #selector(reloadMonitoredDirectories), name: NSWorkspace.didMountNotification, object: nil)
        notifications.addObserver(self, selector: #selector(reloadMonitoredDirectories), name: NSWorkspace.didUnmountNotification, object: nil)
    }
    init(store: FolderStore) { self.store = store; super.init() }
    deinit { NSWorkspace.shared.notificationCenter.removeObserver(self) }

    /// Monitors the system root and each mounted volume without granting file access.
    static func monitoredDirectories(mountedVolumes: [URL]) -> Set<URL> {
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        return Set(([root] + mountedVolumes.filter(\.isFileURL)).map(\.standardizedFileURL))
    }

    /// Refreshes Finder's monitored roots when a local or network volume changes.
    @objc private func reloadMonitoredDirectories() {
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []
        FIFinderSyncController.default().directoryURLs = Self.monitoredDirectories(mountedVolumes: volumes)
    }
    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        menu(directory: FIFinderSyncController.default().targetedURL(), kind: menuKind)
    }
    func menu(directory: URL?, kind: FIMenuKind) -> NSMenu? {
        guard kind == .contextualMenuForContainer, let directory, directory.isFileURL,
              store != nil else { return nil }
        let menu = NSMenu(title: "Alright")
        let group = menu.addItem(withTitle: "Alright", action: nil, keyEquivalent: "")
        group.image = FinderMenuSymbols.image("doc.badge.plus", description: "Alright")
        let submenu = NSMenu(title: "Alright")
        group.submenu = submenu
        let canvas = CanvasSize.atPointer()
        for kind in DocumentKind.allCases {
            if kind == .word || kind == .openDocumentText || kind == .json || kind == .photoshop { submenu.addItem(.separator()) }
            addItem(to: submenu, title: kind.menuTitle, symbol: kind.symbol, path: directory.path,
                    action: .document(kind, canvas))
        }
        submenu.addItem(.separator())
        addItem(to: submenu, title: "New Terminal Window Here", symbol: "terminal", path: directory.path, action: .terminal(.window))
        addItem(to: submenu, title: "New Terminal Tab Here", symbol: "plus.square.on.square", path: directory.path, action: .terminal(.tab))
        return menu
    }

    /// Creates one tag-backed item and bounds snapshots to 64 complete menus.
    private func addItem(to menu: NSMenu, title: String, symbol: String, path: String, action: FinderMenuAction) {
        nextTag += 1
        targets[nextTag] = FinderMenuTarget(path: path, action: action)
        targets.removeValue(forKey: nextTag - 64 * (DocumentKind.allCases.count + 2))
        let item = menu.addItem(withTitle: title, action: #selector(performAction(_:)), keyEquivalent: "")
        item.target = self
        item.tag = nextTag
        item.image = FinderMenuSymbols.image(symbol, description: title)
    }

    /// Consumes the original target once after Finder reconstructs the item.
    func consume(_ item: NSMenuItem) -> FinderMenuTarget? {
        // Finder reconstructs NSMenuItem across processes; only its integer tag survives.
        targets.removeValue(forKey: item.tag)
    }

    /// Enqueues the selected action without opening the settings application.
    @objc private func performAction(_ item: NSMenuItem) {
        guard let target = consume(item), let store else { return }
        do {
            let url: URL
            switch target.action {
            case .document(let kind, let canvas): url = try store.enqueue(path: target.path, kind: kind, canvas: canvas)
            case .terminal(let mode): url = try store.enqueueTerminal(path: target.path, mode: mode)
            }
            submit(url)
        } catch {
            Self.showFailure(error.localizedDescription)
        }
    }

    /// Launchd starts the independent worker when Finder sends a request.
    private func submit(_ request: URL) {
        WorkerRequest { if let message = $0 { Self.showFailure(message) } }.start(request)
    }

    /// Reports asynchronous worker errors without opening the settings app.
    private static func showFailure(_ message: String) {
        NSLog("Alright: %@", message)
        Task { @MainActor in
            let alert = NSAlert()
            alert.messageText = "Alright could not finish"
            alert.informativeText = message
            alert.runModal()
        }
    }
}

enum FinderMenuSymbols {
    static func image(_ name: String, description: String) -> NSImage? {
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: description)?
            .withSymbolConfiguration(.preferringMonochrome()) else { return nil }
        let image = NSImage(size: symbol.size)
        image.lockFocus()
        symbol.draw(in: NSRect(origin: .zero, size: symbol.size))
        NSColor.labelColor.setFill()
        NSRect(origin: .zero, size: symbol.size).fill(using: .sourceIn)
        image.unlockFocus()
        // Finder's menu transport on macOS 27 does not apply template tinting.
        // Bake in the current semantic text color each time a menu is requested;
        // retain template metadata for renderers that do support native tinting.
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }
}
