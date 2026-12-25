import Foundation

public struct BuildTarget: Codable, Sendable {
    public let name: String
    public let module: String
    public let kind: String
    public let dependencies: [String]
    public let productDependencies: [String]
    public let sources: [String]
    public let platforms: [TargetPlatform]
    public let sdk: String?
    public let configuration: String?
}

public struct BuildGraph: Codable, Sendable {
    public let provider: String
    public let targets: [BuildTarget]
    public let notes: [String]

    public static func resolve(workspace: Workspace, scheme: String? = nil, destination: String? = nil,
                               container: String? = nil, configuration: String? = nil) throws -> BuildGraph {
        if scheme == nil, container == nil, workspace.text(at: "Package.swift") != nil {
            return try swiftPM(workspace)
        }
        let selection = try XcodeSelection(workspace: workspace, scheme: scheme, destination: destination,
                                           container: container, configuration: configuration)
        return try xcode(workspace, selection: selection)
    }

    private static func swiftPM(_ workspace: Workspace) throws -> BuildGraph {
        #if os(macOS)
        let command = ["/usr/bin/xcrun", "swift"]
        #else
        let command = [try Doctor.swiftExecutable()]
        #endif
        let result = try LocalTool.run(command + ["package", "--disable-automatic-resolution", "describe", "--type", "json"],
                                       at: workspace.root, timeout: 35, outputLimit: 2_000_000, stdoutOnly: true)
        let package = try result.decode(PackageDescription.self, using: "SwiftPM package describe")
        let platforms = package.platforms.compactMap { platform -> TargetPlatform? in
            guard let name = PlatformSettings.swiftPM[platform.name] else { return nil }
            return TargetPlatform(name: name, deployment: platform.version, origin: "Package.swift")
        }
        let targets = package.targets.map { target in
            let files = target.sources.compactMap { file -> String? in
                let candidate = target.path == "." ? file : target.path + "/" + file
                guard let url = try? workspace.url(for: candidate) else { return nil }
                return workspace.relativePath(url)
            }
            return BuildTarget(name: target.name, module: target.c99name, kind: target.type,
                               dependencies: (target.targetDependencies ?? []).sorted(),
                               productDependencies: (target.productDependencies ?? []).sorted(),
                               sources: files.sorted(), platforms: platforms, sdk: nil, configuration: nil)
        }
        return BuildGraph(provider: "SwiftPM", targets: targets.sorted { $0.name < $1.name }, notes: [])
    }

    private static func xcode(_ workspace: Workspace, selection: XcodeSelection) throws -> BuildGraph {
        let result = try LocalTool.run(selection.arguments + ["-showBuildSettings", "-json"], at: workspace.root,
                                       timeout: 50, outputLimit: 6_000_000, stdoutOnly: true)
        let settings = try result.decode([XcodeSettings].self, using: "Xcode effective build settings")
        if settings.isEmpty {
            guard workspace.text(at: "Package.swift") != nil else {
                throw ForgeError.message("Xcode returned no effective target settings for the selected scheme and destination.")
            }
            let package = try swiftPM(workspace)
            return BuildGraph(provider: package.provider, targets: package.targets,
                              notes: ["Xcode returned no effective settings for this package scheme. Target membership comes from SwiftPM."])
        }
        let projects = Set(settings.compactMap { row -> String? in
            guard let path = row.buildSettings["PROJECT_FILE_PATH"],
                  let relative = workspace.relativePath(URL(fileURLWithPath: path)) else { return nil }
            return relative
        })
        var declarations: [String: XcodeDeclaration] = [:]
        for project in projects.sorted() {
            if let text = workspace.text(at: project + "/project.pbxproj") {
                declarations.merge(XcodeDeclaration.read(text, projectFile: project + "/project.pbxproj",
                                                         workspace: workspace)) { old, _ in old }
            }
            if let text = workspace.text(at: project + "/project.xcproj"),
               let manifest = NativeXcodeManifest.parse(text),
               let url = try? workspace.url(for: project) {
                for target in manifest.targets {
                    declarations[url.path + ":" + target.name] = XcodeDeclaration(
                        sources: manifest.sources(for: target.name, project: url, workspace: workspace),
                        dependencies: target.dependencies, products: [])
                }
            }
        }
        let targets = settings.map { row in
            let values = row.buildSettings
            let name = row.target ?? values["TARGET_NAME"] ?? "Unknown"
            let id = (values["PROJECT_FILE_PATH"] ?? "") + ":" + name
            let decl = declarations[id]
            return BuildTarget(name: name, module: values["PRODUCT_MODULE_NAME"] ?? name,
                               kind: values["PRODUCT_TYPE"] ?? "target",
                               dependencies: decl?.dependencies ?? [], productDependencies: decl?.products ?? [],
                               sources: decl?.sources ?? [], platforms: PlatformSettings.effective(values, origin: name),
                               sdk: values["SDK_NAME"], configuration: values["CONFIGURATION"])
        }
        let notes = [
            "Effective settings reflect the selected scheme, configuration and destination.",
            "Target edges and source membership reflect explicit project-file entries. Synchronized folders and implicit scheme dependencies may require the build log."
        ]
        return BuildGraph(provider: "Xcode", targets: targets.sorted { $0.name < $1.name }, notes: notes)
    }
}

private struct PackageDescription: Decodable {
    struct Platform: Decodable {
        let name: String
        let version: String
    }
    struct Target: Decodable {
        let name: String
        let c99name: String
        let path: String
        let type: String
        let sources: [String]
        let targetDependencies: [String]?
        let productDependencies: [String]?

        enum CodingKeys: String, CodingKey {
            case name, c99name, path, type, sources
            case targetDependencies = "target_dependencies"
            case productDependencies = "product_dependencies"
        }
    }
    let platforms: [Platform]
    let targets: [Target]
}

private struct XcodeSettings: Decodable {
    let target: String?
    let buildSettings: [String: String]
}

enum PlatformSettings {
    static let swiftPM = ["ios": "iOS", "macos": "macOS", "tvos": "tvOS", "watchos": "watchOS",
                          "visionos": "visionOS", "maccatalyst": "macCatalyst", "driverkit": "DriverKit"]
    static let settings = ["IPHONEOS_DEPLOYMENT_TARGET": "iOS", "MACOSX_DEPLOYMENT_TARGET": "macOS",
                           "TVOS_DEPLOYMENT_TARGET": "tvOS", "WATCHOS_DEPLOYMENT_TARGET": "watchOS",
                           "XROS_DEPLOYMENT_TARGET": "visionOS", "DRIVERKIT_DEPLOYMENT_TARGET": "DriverKit"]

    static func effective(_ values: [String: String], origin: String) -> [TargetPlatform] {
        let platform = values["PLATFORM_NAME"] ?? ""
        let sdk = ["iphoneos": "iOS", "iphonesimulator": "iOS", "macosx": "macOS",
                   "appletvos": "tvOS", "appletvsimulator": "tvOS", "watchos": "watchOS",
                   "watchsimulator": "watchOS", "xros": "visionOS", "xrsimulator": "visionOS", "driverkit": "DriverKit"]
        var result: [TargetPlatform] = []
        if values["IS_MACCATALYST"] == "YES" || values["EFFECTIVE_PLATFORM_NAME"] == "-maccatalyst" {
            return [TargetPlatform(name: "macCatalyst", deployment: values["IPHONEOS_DEPLOYMENT_TARGET"], origin: origin)]
        }
        for (key, name) in settings.sorted(by: { $0.key < $1.key }) where sdk[platform] == nil || name == sdk[platform] {
            guard let deployment = values[key], deployment.first?.isNumber == true else { continue }
            result.append(TargetPlatform(name: name, deployment: deployment, origin: origin))
            if name == "iOS", values["TARGETED_DEVICE_FAMILY"]?.split(separator: ",")
                .contains(where: { $0.trimmingCharacters(in: .whitespaces) == "2" }) == true {
                result.append(TargetPlatform(name: "iPadOS", deployment: deployment, origin: origin))
            }
        }
        return result
    }
}

private struct XcodeDeclaration {
    let sources: [String]
    let dependencies: [String]
    let products: [String]

    static func read(_ text: String, projectFile: String, workspace: Workspace) -> [String: XcodeDeclaration] {
        guard let decoded = try? PropertyListSerialization.propertyList(from: Data(text.utf8), options: [], format: nil),
              let plist = decoded as? [String: Any], let objects = plist["objects"] as? [String: [String: Any]],
              let project = try? workspace.url(for: projectFile).deletingLastPathComponent() else { return [:] }
        let base = project.deletingLastPathComponent()
        var parents: [String: String] = [:]
        for (id, value) in objects {
            for child in value["children"] as? [String] ?? [] { parents[child] = id }
        }
        func url(for id: String, depth: Int = 0) -> URL? {
            guard depth < 40, let object = objects[id] else { return nil }
            let path = object["path"] as? String ?? ""
            let tree = object["sourceTree"] as? String ?? "<group>"
            let parent: URL
            switch tree {
            case "SOURCE_ROOT", "PROJECT_DIR": parent = base
            case "<group>": parent = parents[id].flatMap { url(for: $0, depth: depth + 1) } ?? base
            default: return nil
            }
            return parent.appendingPathComponent(path).standardizedFileURL
        }
        var result: [String: XcodeDeclaration] = [:]
        for value in objects.values where ["PBXNativeTarget", "PBXAggregateTarget", "PBXLegacyTarget"].contains(value["isa"] as? String ?? "") {
            guard let name = value["name"] as? String else { continue }
            let phases = (value["buildPhases"] as? [String] ?? []).compactMap { objects[$0] }
            let sources = phases.filter { $0["isa"] as? String == "PBXSourcesBuildPhase" }
                .flatMap { $0["files"] as? [String] ?? [] }
                .compactMap { objects[$0]?["fileRef"] as? String }
                .compactMap { url(for: $0).flatMap(workspace.relativePath) }
            let dependencies = (value["dependencies"] as? [String] ?? []).compactMap { dependency -> String? in
                guard let edge = objects[dependency] else { return nil }
                if let target = edge["target"] as? String { return objects[target]?["name"] as? String }
                if let proxy = edge["targetProxy"] as? String { return objects[proxy]?["remoteInfo"] as? String }
                return edge["name"] as? String
            }
            let products = (value["packageProductDependencies"] as? [String] ?? [])
                .compactMap { objects[$0]?["productName"] as? String }
            result[project.path + ":" + name] = XcodeDeclaration(sources: Set(sources).sorted(),
                                                               dependencies: Set(dependencies).sorted(), products: Set(products).sorted())
        }
        return result
    }
}

struct NativeXcodeManifest: Decodable {
    struct Target: Decodable {
        let name: String
        let dependencies: [String]
        let settings: [String: String]

        enum CodingKeys: String, CodingKey {
            case name, dependencies
            case settings = "build-settings"
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            name = try values.decode(String.self, forKey: .name)
            dependencies = (try? values.decode([String].self, forKey: .dependencies)) ?? []
            settings = (try? values.decode([String: String].self, forKey: .settings)) ?? [:]
        }
    }

    struct File: Decodable {
        let path: String?
        let membership: [String]?
        let children: [File]?

        enum CodingKeys: String, CodingKey {
            case path, children
            case membership = "target-membership"
        }
    }

    let targets: [Target]
    let configurations: [String]?
    let settings: [String: String]?
    let files: [File]?

    enum CodingKeys: String, CodingKey {
        case targets, configurations, files
        case settings = "build-settings"
    }

    static func parse(_ text: String) -> NativeXcodeManifest? {
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        return try? decoder.decode(Self.self, from: Data(text.utf8))
    }

    func sources(for name: String, project: URL, workspace: Workspace) -> [String] {
        func collect(_ files: [File], parent: URL) -> [String] {
            files.flatMap { file -> [String] in
                let stored = file.path ?? ""
                guard !stored.hasPrefix("<") || stored.hasPrefix("<SRCROOT>/") else { return [] }
                let base = stored.hasPrefix("<SRCROOT>/") ? project.deletingLastPathComponent() : parent
                let path = stored.hasPrefix("<SRCROOT>/") ? String(stored.dropFirst(10)) : stored
                let url = base.appendingPathComponent(path).standardizedFileURL
                if let children = file.children { return collect(children, parent: url) }
                guard file.membership?.contains(name + "/compile-sources") == true,
                      let relative = workspace.relativePath(url) else { return [] }
                return [relative]
            }
        }
        return Set(collect(files ?? [], parent: project.deletingLastPathComponent())).sorted()
    }
}

extension Workspace {
    func relativePath(_ url: URL) -> String? {
        let candidate = url.standardizedFileURL.resolvingSymlinksInPath().path
        let prefix = root.path == "/" ? "/" : root.path + "/"
        guard candidate.hasPrefix(prefix) else { return nil }
        return String(candidate.dropFirst(prefix.count))
    }
}

extension CommandResult {
    func decode<T: Decodable>(_ type: T.Type, using operation: String) throws -> T {
        guard status == 0, !timedOut, !truncated else {
            throw ForgeError.message("\(operation) failed (status \(status), timed out: \(timedOut), truncated: \(truncated)).")
        }
        do {
            return try JSONDecoder().decode(type, from: Data(output.utf8))
        } catch {
            throw ForgeError.message("\(operation) did not return the expected JSON.")
        }
    }
}
