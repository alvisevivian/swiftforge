import Foundation

public struct Workspace: Sendable {
    public let root: URL
    public let configuration: Configuration

    public init(path: String = ".", discover: Bool = true) throws {
        let start = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: start.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ForgeError.message("Directory does not exist: \(path)")
        }
        var candidate = start
        while discover && candidate.path != "/" {
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: candidate.path)) ?? []
            if entries.contains(where: {
                [".swiftforge.json", "Package.swift", ".git"].contains($0) ||
                    $0.hasSuffix(".xcodeproj") || $0.hasSuffix(".xcworkspace")
            }) {
                break
            }
            candidate.deleteLastPathComponent()
        }
        root = discover && candidate.path != "/" ? candidate : start
        let config = root.appendingPathComponent(".swiftforge.json")
        let attributes = try? config.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        if FileManager.default.fileExists(atPath: config.path) {
            guard attributes?.isRegularFile == true, attributes?.isSymbolicLink == false,
                  (attributes?.fileSize ?? Int.max) <= 128_000 else {
                throw ForgeError.message("Invalid .swiftforge.json file.")
            }
            configuration = try JSONDecoder().decode(Configuration.self, from: Data(contentsOf: config))
        } else {
            configuration = Configuration()
        }
    }

    public func url(for path: String) throws -> URL {
        let url = root.appendingPathComponent(path).standardizedFileURL
        let prefix = root.path == "/" ? "/" : root.path + "/"
        guard !path.hasPrefix("/"), url.path.hasPrefix(prefix),
              url.resolvingSymlinksInPath().path == url.path else {
            throw ForgeError.message("Path escapes the project or uses a symbolic link: \(path)")
        }
        return url
    }

    public func text(at path: String) -> String? {
        guard let url = try? url(for: path),
              let attributes = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              attributes.isRegularFile == true,
              (attributes.fileSize ?? Int.max) <= configuration.maxFileBytes,
              let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let bytes = try? file.read(upToCount: configuration.maxFileBytes + 1),
              bytes.count <= configuration.maxFileBytes else { return nil }
        return String(data: bytes, encoding: .utf8)
    }

    func inventory(deadline: Date) throws -> (paths: [String], truncated: Bool) {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        guard let entries = FileManager.default.enumerator(atPath: root.path) else {
            throw ForgeError.message("Could not enumerate the project.")
        }
        var paths: [String] = []
        var visited = 0
        for case let relative as String in entries {
            visited += 1
            if Date() > deadline { throw ForgeError.message("Project scan exceeded its time limit.") }
            if visited > configuration.maxFiles * 30 { return (paths.sorted(), true) }
            let file = root.appendingPathComponent(relative)
            let values = try? file.resourceValues(forKeys: Set(keys))
            if values?.isSymbolicLink == true || Self.excluded(relative, prefixes: configuration.exclude) {
                entries.skipDescendants()
                continue
            }
            guard values?.isRegularFile == true else { continue }
            let names = ["Package.resolved", "project.pbxproj", "project.xcproj", "contents.xcworkspacedata"]
            let extensions = ["swift", "xcconfig", "xcprivacy", "entitlements", "xcstrings", "strings", "plist"]
            guard names.contains(file.lastPathComponent) || extensions.contains(file.pathExtension) else { continue }
            if paths.count == configuration.maxFiles { return (paths.sorted(), true) }
            paths.append(relative)
        }
        return (paths.sorted(), false)
    }

    private static func excluded(_ path: String, prefixes: [String]) -> Bool {
        let name = path.split(separator: "/").last?.lowercased() ?? ""
        let directories: Set<String> = ["build", "deriveddata", "pods", "carthage", "vendor", "node_modules",
                                         "xcuserdata", "generated", "secrets", "credentials", "privatekeys"]
        return name.hasPrefix(".") || directories.contains(String(name)) ||
            name.hasSuffix(".generated.swift") || name.hasSuffix(".g.swift") ||
            name.contains("secret") || name.contains("credential") ||
            prefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }
}
