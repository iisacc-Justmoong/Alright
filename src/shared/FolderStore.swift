import Foundation
import Darwin

struct GrantedFolder: Codable, Equatable {
    let id: String
    let path: String
    let bookmark: Data
    let device: Int32
    let inode: UInt64
}
struct DocumentRequest: Codable {
    let id: String
    let folderID: String?
    let path: String
    let created: Date
    let version: Int
    var kind: DocumentKind? = nil
    var canvas: CanvasSize? = nil
    var documentKind: DocumentKind { kind ?? .text }
}

final class FolderStore {
    static let changed = Notification.Name("com.iisacc.Alright.foldersChanged")
    let directory: URL
    init(directory: URL) { self.directory = directory }

    static func shared() throws -> FolderStore {
        guard let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: BuildConfiguration.appGroup) else {
            throw AlrightError(message: "Shared storage is unavailable. Check app signing and the App Group.")
        }
        try IisaccFileProvider.createDirectory(at: directory, withIntermediateDirectories: true)
        return FolderStore(directory: directory)
    }
    private var configurationURL: URL { directory.appendingPathComponent("folders.plist") }
    var folders: [GrantedFolder] {
        guard let data = try? Data(contentsOf: configurationURL) else { return [] }
        return (try? PropertyListDecoder().decode([GrantedFolder].self, from: data)) ?? []
    }
    func save(_ folders: [GrantedFolder]) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try IisaccFileProvider.write(encoder.encode(folders), to: configurationURL, options: .atomic)
        DistributedNotificationCenter.default().postNotificationName(Self.changed, object: nil, userInfo: nil, deliverImmediately: true)
    }
    /// Saves a user-selected folder; refreshing replaces an obsolete grant and its identity.
    @discardableResult func add(_ url: URL, refresh: Bool = false) throws -> GrantedFolder {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let canonical = url.resolvingSymlinksInPath().standardizedFileURL
        var info = stat()
        guard stat(canonical.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else {
            throw AlrightError(message: "Choose an accessible folder.")
        }
        let bookmark = try canonical.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        var entries = folders
        let existing = entries.firstIndex { $0.path == canonical.path }
        if let existing, !refresh { return entries[existing] }
        let entry = GrantedFolder(id: UUID().uuidString, path: canonical.path, bookmark: bookmark, device: info.st_dev, inode: info.st_ino)
        if let existing { entries[existing] = entry } else { entries.append(entry) }
        try save(entries)
        return entry
    }
    func remove(id: String) throws { try save(folders.filter { $0.id != id }) }
    /// Compares whole path components so a sibling cannot inherit a folder grant.
    static func contains(root: String, path: String) -> Bool {
        path == root || path.hasPrefix(root == "/" ? "/" : root + "/")
    }
    func folder(containing path: String) -> GrantedFolder? {
        folders.filter { Self.contains(root: $0.path, path: path) }
            .max { $0.path.count < $1.path.count }
    }
    /// Version 4 requests do not require a previously registered folder.
    func enqueue(path: String, folderID: String? = nil, kind: DocumentKind = .text, canvas: CanvasSize = CanvasSize.atPointer()) throws -> URL {
        let request = DocumentRequest(id: UUID().uuidString, folderID: folderID, path: path, created: Date(), version: folderID == nil ? 4 : 3, kind: kind, canvas: canvas)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try IisaccFileProvider.write(encoder.encode(request), to: file(request.id, suffix: "request"), options: .withoutOverwriting)
        return URL(string: "alright://create-document/" + request.id)!
    }

    /// Stores a one-time terminal action without requiring a file-write grant.
    func enqueueTerminal(path: String, mode: TerminalMode) throws -> URL {
        guard Self.validTarget(path) else { throw AlrightError(message: "Choose an absolute folder path without traversal components.") }
        let request = TerminalRequest(id: UUID().uuidString, path: path, created: Date(), mode: mode)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try IisaccFileProvider.write(encoder.encode(request), to: file(request.id, suffix: "request"), options: .withoutOverwriting)
        return URL(string: "alright://open-terminal/" + request.id)!
    }

    private func file(_ id: String, suffix: String) -> URL { directory.appendingPathComponent(id + "." + suffix) }

    /// Atomically claims only a well-formed opaque request for an allowed action.
    private func claimFile(_ url: URL, hosts: [String]) throws -> (String, URL) {
        let id = url.lastPathComponent
        guard url.scheme == "alright", hosts.contains(url.host ?? ""), url.query == nil, url.fragment == nil,
              url.user == nil, url.password == nil, url.port == nil,
              UUID(uuidString: id) != nil, url.path == "/" + id else {
            throw AlrightError(message: "Invalid Finder request.")
        }
        let claimed = file(id, suffix: "processing")
        guard renamex_np(file(id, suffix: "request").path, claimed.path, UInt32(RENAME_EXCL)) == 0 else {
            throw AlrightError(message: "This Finder request is missing or has already been handled.")
        }
        return (id, claimed)
    }

    /// Requires an absolute, NUL-free path with no traversal components.
    private static func validTarget(_ path: String) -> Bool {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        return path.hasPrefix("/") && !path.contains("\0") && !components.contains(".") && !components.contains("..")
    }

    func claim(_ url: URL) throws -> DocumentRequest {
        let (id, claimed) = try claimFile(url, hosts: ["new-text", "create-document"])
        do {
            let request = try PropertyListDecoder().decode(DocumentRequest.self, from: Data(contentsOf: claimed))
            let hasLegacyGrant = request.folderID.map { !$0.isEmpty } ?? false
            let supported = (request.version == 1 && hasLegacyGrant && request.kind == nil)
                || (request.version == 2 && hasLegacyGrant && request.kind != nil)
                || (request.version == 3 && hasLegacyGrant && request.kind != nil && request.canvas != nil)
                || (request.version == 4 && request.folderID == nil && request.kind != nil && request.canvas != nil)
            guard request.id == id, supported, Self.validTarget(request.path),
                  abs(request.created.timeIntervalSinceNow) <= 300 else {
                throw AlrightError(message: "The Finder request expired or is invalid. Choose a document from Alright again.")
            }
            if let canvas = request.canvas { try canvas.validate() }
            return request
        } catch {
            try? FileManager.default.removeItem(at: claimed)
            throw error
        }
    }

    /// Claims and validates a terminal request exactly once.
    func claimTerminal(_ url: URL) throws -> TerminalRequest {
        let (id, claimed) = try claimFile(url, hosts: ["open-terminal"])
        do {
            let request = try PropertyListDecoder().decode(TerminalRequest.self, from: Data(contentsOf: claimed))
            guard request.id == id, request.version == 1, Self.validTarget(request.path),
                  abs(request.created.timeIntervalSinceNow) <= 300 else {
                throw AlrightError(message: "The terminal request expired or is invalid. Choose it from Alright again.")
            }
            return request
        } catch {
            try? FileManager.default.removeItem(at: claimed)
            throw error
        }
    }

    func finish(_ request: DocumentRequest) { try? FileManager.default.removeItem(at: file(request.id, suffix: "processing")) }
    /// Removes a claimed terminal request after success or failure.
    func finishTerminal(_ request: TerminalRequest) { try? FileManager.default.removeItem(at: file(request.id, suffix: "processing")) }
    func resolve(_ folder: GrantedFolder) throws -> URL {
        var stale = false
        let url = try URL(resolvingBookmarkData: folder.bookmark, options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, url.path == folder.path else {
            throw AlrightError(message: "Folder access changed. Remove this folder and add it again.")
        }
        return url
    }
}
