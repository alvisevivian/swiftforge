import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

struct FileRevision: Codable, Equatable {
    let identity: UInt64
    let size: Int
    let modifiedSeconds: Int64
    let modifiedNanos: Int64
    let changeSeconds: Int64
    let changeNanos: Int64

    init?(_ url: URL, maxBytes: Int) {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              (0...maxBytes).contains(Int(info.st_size)) else { return nil }
        identity = UInt64(info.st_ino)
        size = Int(info.st_size)
        #if canImport(Darwin)
        let modified = info.st_mtimespec
        let changed = info.st_ctimespec
        #else
        let modified = info.st_mtim
        let changed = info.st_ctim
        #endif
        modifiedSeconds = Int64(modified.tv_sec)
        modifiedNanos = Int64(modified.tv_nsec)
        changeSeconds = Int64(changed.tv_sec)
        changeNanos = Int64(changed.tv_nsec)
    }
}

struct SourceIndex {
    struct Entry: Codable {
        let revision: FileRevision
        let file: ParsedFile
    }

    private struct Storage: Codable {
        let version: String
        let branchBudget: Int
        let entries: [String: Entry]
    }

    private let workspace: Workspace
    private var entries: [String: Entry] = [:]
    private var bytes = 0
    private var dirty = false
    private static let byteBudget = 24_000_000

    init(workspace: Workspace) {
        self.workspace = workspace
        guard workspace.configuration.persistentIndex,
              let url = try? workspace.url(for: ".swiftforge/index.json"),
              FileRevision(url, maxBytes: Self.byteBudget) != nil,
              let data = try? Data(contentsOf: url),
              let storage = try? JSONDecoder().decode(Storage.self, from: data),
              storage.version == forgeVersion, storage.branchBudget == workspace.configuration.maxBranchPoints else { return }
        entries = storage.entries
        bytes = entries.values.reduce(0) { $0 + $1.revision.size }
    }

    mutating func retain(_ paths: Set<String>) {
        let stale = entries.keys.filter { !paths.contains($0) }
        for path in stale { discard(path) }
    }

    mutating func parse(_ path: String) -> ParsedFile? {
        guard let url = try? workspace.url(for: path),
              let revision = FileRevision(url, maxBytes: workspace.configuration.maxFileBytes) else {
            discard(path)
            return nil
        }
        if let entry = entries[path], entry.revision == revision { return entry.file }
        discard(path)
        guard let text = workspace.text(at: path) else { return nil }
        let file = SwiftAnalysis.parse(text, path: path, configuration: workspace.configuration)
        if bytes + revision.size <= Self.byteBudget,
           FileRevision(url, maxBytes: workspace.configuration.maxFileBytes) == revision {
            bytes += revision.size
            entries[path] = Entry(revision: revision, file: file)
            dirty = true
        }
        return file
    }

    mutating func flush() {
        guard dirty, workspace.configuration.persistentIndex,
              let directory = try? workspace.url(for: ".swiftforge"),
              let url = try? workspace.url(for: ".swiftforge/index.json"),
              let data = try? JSONEncoder().encode(Storage(version: forgeVersion,
                branchBudget: workspace.configuration.maxBranchPoints, entries: entries)),
              data.count <= Self.byteBudget else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
        } catch {
            guard (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return }
        }
        if (try? data.write(to: url, options: .atomic)) != nil { dirty = false }
    }

    private mutating func discard(_ path: String) {
        if let removed = entries.removeValue(forKey: path) {
            bytes -= removed.revision.size
            dirty = true
        }
    }
}
