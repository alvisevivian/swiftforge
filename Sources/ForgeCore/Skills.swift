import Foundation

public struct SkillInfo: Codable, Sendable {
    public let name: String
    public let category: String
    public let description: String
}

public struct SkillCatalog {
    private let root: URL
    private let categories = ["design", "engineering", "evaluation", "platforms"]

    public init(root explicit: String? = nil, near project: URL? = nil) throws {
        let env = ProcessInfo.processInfo.environment["SWIFTFORGE_SKILLS"]
        let binary = Bundle.main.executableURL?.resolvingSymlinksInPath().deletingLastPathComponent()
        var choices: [URL] = []
        if let location = explicit ?? env {
            choices = [URL(fileURLWithPath: location, isDirectory: true)]
        } else {
            if let binary {
                choices += [binary.appendingPathComponent("../share/swiftforge/skills"),
                            binary.appendingPathComponent("../skills")]
                var ancestor = binary
                for _ in 0..<6 {
                    choices.append(ancestor.appendingPathComponent("skills"))
                    ancestor.deleteLastPathComponent()
                }
            }
            if let project { choices.append(project.appendingPathComponent("skills")) }
            choices.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("skills"))
        }
        guard let found = choices.first(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent("engineering").path) }) else {
            throw ForgeError.message("Skill catalog unavailable. Set SWIFTFORGE_SKILLS or supply --catalog.")
        }
        root = found.standardizedFileURL.resolvingSymlinksInPath()
    }

    public func list() throws -> [SkillInfo] {
        var result: [SkillInfo] = []
        for category in categories {
            let folder = root.appendingPathComponent(category)
            let entries = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            for name in entries.sorted() where isName(name) {
                let url = folder.appendingPathComponent(name).appendingPathComponent("SKILL.md")
                guard let text = try? read(url) else { continue }
                let lines = text.components(separatedBy: "\n")
                guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---"),
                      lines[1..<end].contains("name: " + name),
                      let description = lines[1..<end].first(where: { $0.hasPrefix("description: ") })
                else { continue }
                result.append(SkillInfo(name: name, category: category, description: String(description.dropFirst(13))))
            }
        }
        return result
    }

    public func content(_ name: String) throws -> String {
        guard isName(name) else { throw ForgeError.message("Invalid skill name.") }
        guard let info = try list().first(where: { $0.name == name }) else { throw ForgeError.message("Unknown skill: \(name)") }
        return try read(directory(info).appendingPathComponent("SKILL.md"))
    }

    public func install(_ name: String?, destination: URL, update: Bool = false) throws -> [String] {
        let fm = FileManager.default
        let catalog = try list()
        if let name, !catalog.contains(where: { $0.name == name }) {
            throw ForgeError.message("Unknown skill: \(name)")
        }
        let selected = catalog.filter { info in
            (name == nil || name == info.name) &&
                (!update || fm.fileExists(atPath: destination.appendingPathComponent(info.name).appendingPathComponent(".swiftforge-managed").path))
        }
        if selected.isEmpty && name != nil { throw ForgeError.message("The selected skill is not managed at the destination.") }
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let base = destination.standardizedFileURL.resolvingSymlinksInPath()
        for skill in selected {
            let source = directory(skill)
            let target = base.appendingPathComponent(skill.name)
            let exists = fm.fileExists(atPath: target.path)
            let content = try read(source.appendingPathComponent("SKILL.md"))
            if exists {
                try updateSkill(at: target, content: content, enabled: update)
                continue
            }
            let staging = base.appendingPathComponent(".swiftforge-" + UUID().uuidString)
            try fm.createDirectory(at: staging, withIntermediateDirectories: false)
            defer { try? fm.removeItem(at: staging) }
            try content.write(to: staging.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
            try content.write(to: staging.appendingPathComponent(".swiftforge-managed"), atomically: true, encoding: .utf8)
            try fm.moveItem(at: staging, to: target)
        }
        return selected.map(\.name)
    }

    private func updateSkill(at target: URL, content: String, enabled: Bool) throws {
        let marker = target.appendingPathComponent(".swiftforge-managed")
        let installed = target.appendingPathComponent("SKILL.md")
        guard enabled, target.resolvingSymlinksInPath().path == target.path,
              let managed = try? read(marker, maxBytes: 256_000), let existing = try? read(installed) else {
            throw ForgeError.message("Skill already exists or was edited: \(target.path)")
        }
        let pendingPrefix = "# SwiftForge update journal\n"
        let snapshots: [String]
        if managed.hasPrefix(pendingPrefix) {
            let bytes = Data(managed.dropFirst(pendingPrefix.count).utf8)
            snapshots = (try? JSONDecoder().decode([String].self, from: bytes)) ?? []
        } else {
            snapshots = [managed]
        }
        guard snapshots.contains(existing) else {
            throw ForgeError.message("Skill already exists or was edited: \(target.path)")
        }
        if existing == content {
            if managed.hasPrefix(pendingPrefix) {
                try content.write(to: marker, atomically: true, encoding: .utf8)
            }
            return
        }
        let journal = try pendingPrefix + forgeJSON([existing, content])
        guard journal.utf8.count <= 256_000 else { throw ForgeError.message("Skill update journal exceeds the size limit.") }
        try journal.write(to: marker, atomically: true, encoding: .utf8)
        try content.write(to: installed, atomically: true, encoding: .utf8)
        try content.write(to: marker, atomically: true, encoding: .utf8)
    }

    private func read(_ url: URL, maxBytes: Int = 64_000) throws -> String {
        let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard url.resolvingSymlinksInPath().path == url.path, attributes.isRegularFile == true,
              (attributes.fileSize ?? Int.max) <= maxBytes else { throw ForgeError.message("Invalid skill file.") }
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func directory(_ skill: SkillInfo) -> URL {
        root.appendingPathComponent(skill.category).appendingPathComponent(skill.name)
    }

    private func isName(_ name: String) -> Bool {
        name.range(of: #"^[a-z0-9]+(?:-[a-z0-9]+)*$"#, options: .regularExpression) != nil
    }
}
