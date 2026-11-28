import Foundation
import Darwin

/// A cancelled system folder picker is not a document-creation failure.
enum DocumentServiceError: Error {
    case accessCancelled
}

/// Resolves Finder requests and keeps file access separate from menu visibility.
struct DocumentService {
    var templates: URL = Bundle.main.resourceURL!.appendingPathComponent("DocumentTemplates")
    let store: FolderStore
    var requiresFolderAccess = BuildConfiguration.appStore

    /// Claims a request once, then creates in its target using the applicable grant.
    func create(requestURL: URL, authorize: ((URL) throws -> GrantedFolder?)? = nil) throws -> URL {
        let request = try store.claim(requestURL)
        defer { store.finish(request) }

        if request.version < 4 {
            guard let folder = store.folder(containing: request.path), folder.id == request.folderID else {
                throw AlrightError(message: "This folder is no longer registered. Add it in Alright again.")
            }
            return try create(request, target: request.path, folder: folder)
        }

        // Finder may supply a symbolic-link path. The clicked directory itself,
        // rather than an arbitrary registered ancestor, is the global target.
        let target = URL(fileURLWithPath: request.path, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        if !requiresFolderAccess {
            return try create(request, root: target.path, relative: "")
        }

        if let folder = store.folder(containing: target.path), let root = try? startAccess(to: folder) {
            defer { root.stopAccessingSecurityScopedResource() }
            return try create(request, target: target.path, folder: folder, root: root)
        }
        guard let authorize else {
            throw AlrightError(message: "Allow access to this folder before creating a document.")
        }
        guard let folder = try authorize(target) else { throw DocumentServiceError.accessCancelled }
        guard FolderStore.contains(root: folder.path, path: target.path) else {
            throw AlrightError(message: "Choose the target folder or one of its parent folders.")
        }
        return try create(request, target: target.path, folder: folder)
    }

    /// Starts a stored security scope and verifies that its directory is unchanged.
    private func startAccess(to folder: GrantedFolder) throws -> URL {
        let root = try store.resolve(folder)
        guard root.startAccessingSecurityScopedResource() else {
            throw AlrightError(message: "Folder access was denied. Remove the folder and add it again.")
        }
        var info = stat()
        guard stat(root.path, &info) == 0, info.st_dev == folder.device, info.st_ino == folder.inode else {
            root.stopAccessingSecurityScopedResource()
            throw AlrightError(message: "The registered folder was replaced or moved. Add it again.")
        }
        return root
    }

    /// Creates beneath an authorized root without following intervening symlinks.
    private func create(_ request: DocumentRequest, target: String, folder: GrantedFolder) throws -> URL {
        let root = try startAccess(to: folder)
        defer { root.stopAccessingSecurityScopedResource() }
        return try create(request, target: target, folder: folder, root: root)
    }

    /// Converts an authorized target into the relative path consumed by iiFileProvider.
    private func create(_ request: DocumentRequest, target: String, folder: GrantedFolder, root: URL) throws -> URL {
        guard FolderStore.contains(root: folder.path, path: target) else {
            throw AlrightError(message: "The target is outside the authorized folder.")
        }
        let relative = target == root.path ? "" : String(target.dropFirst(root.path == "/" ? 1 : root.path.count + 1))
        return try create(request, root: root.path, relative: relative)
    }

    /// Publishes a complete document using iiFileProvider's exclusive creation.
    private func create(_ request: DocumentRequest, root: String, relative: String) throws -> URL {
        let kind = request.documentKind
        let content = try kind.contents(templates: templates, canvas: request.canvas ?? CanvasSize.atPointer())
        return try DocumentCreator.create(root: root, relative: relative, kind: kind, content: content)
    }
}
