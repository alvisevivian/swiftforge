import Foundation

struct XcodeSelection {
    let arguments: [String]

    init(workspace: Workspace, scheme: String?, destination: String?, container: String?, configuration: String?) throws {
        #if os(macOS)
        guard let scheme, !scheme.isEmpty, !scheme.hasPrefix("-"),
              let destination, !destination.isEmpty, !destination.hasPrefix("-"),
              configuration?.hasPrefix("-") != true else {
            throw ForgeError.message("Select an Xcode scheme and destination explicitly.")
        }
        let files = try workspace.inventory(deadline: Date().addingTimeInterval(10)).paths
        let candidates = Set(files.compactMap { path -> String? in
            if path.hasSuffix(".xcodeproj/project.pbxproj") || path.hasSuffix(".xcodeproj/project.xcproj") ||
                (path.hasSuffix(".xcworkspace/contents.xcworkspacedata") && !path.contains(".xcodeproj/")) {
                return (path as NSString).deletingLastPathComponent
            }
            return nil
        }).sorted()
        var command = ["/usr/bin/xcrun", "xcodebuild"]
        if let selected = container ?? (candidates.count == 1 ? candidates.first : nil) {
            guard candidates.contains(selected) else { throw ForgeError.message("Select a detected Xcode container.") }
            command += [selected.hasSuffix(".xcworkspace") ? "-workspace" : "-project", try workspace.url(for: selected).path]
        } else if !candidates.isEmpty || !files.contains("Package.swift") {
            throw ForgeError.message("Select a detected Xcode container explicitly.")
        }
        command += ["-scheme", scheme, "-destination", destination, "-disableAutomaticPackageResolution"]
        if let configuration { command += ["-configuration", configuration] }
        arguments = command
        #else
        throw ForgeError.message("Xcode operations require macOS and Xcode.")
        #endif
    }
}

public struct TestSummary: Codable, Sendable {
    public let totalTestCount: Int?
    public let passedTests: Int?
    public let failedTests: Int?
    public let skippedTests: Int?
    public let result: String?
}

public struct RuntimeReport: Codable, Sendable {
    public let execution: CommandResult
    public let summary: TestSummary?
    public let diagnostics: [String]
}

public enum Runtime {
    public struct Simulator: Codable, Sendable {
        public let id: String
        public let name: String
        public let runtime: String
        public let state: String
        public let available: Bool
    }

    private struct SimulatorResponse: Decodable {
        struct Device: Decodable {
            let udid: String
            let name: String
            let state: String
            let isAvailable: Bool
        }
        let devices: [String: [Device]]
    }

    public static func simulators(workspace: Workspace) throws -> [Simulator] {
        #if os(macOS)
        let result = try LocalTool.run(["/usr/bin/xcrun", "simctl", "list", "devices", "-j"], at: workspace.root,
                                       timeout: 15, outputLimit: 700_000, stdoutOnly: true)
        let response = try result.decode(SimulatorResponse.self, using: "CoreSimulator device inventory")
        return response.devices.flatMap { runtime, devices in
            devices.map { Simulator(id: $0.udid, name: $0.name, runtime: runtime,
                                    state: $0.state, available: $0.isAvailable) }
        }.sorted { ($0.runtime, $0.name, $0.id) < ($1.runtime, $1.name, $1.id) }
        #else
        throw ForgeError.message("Simulator enumeration requires macOS and Xcode.")
        #endif
    }


    public static func test(workspace: Workspace, scheme: String, destination: String, container: String? = nil,
                            configuration: String? = nil, only: String? = nil, timeout: Int = 120) throws -> RuntimeReport {
        guard (15...600).contains(timeout) else { throw ForgeError.message("Test timeout must be 15–600 seconds.") }
        if let only, only.isEmpty || only.hasPrefix("@") || only.contains(where: \.isNewline) {
            throw ForgeError.message("Provide one Xcode test identifier.")
        }
        let selection = try XcodeSelection(workspace: workspace, scheme: scheme, destination: destination,
                                           container: container, configuration: configuration)
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("swiftforge-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: staging) }
        let bundle = staging.appendingPathComponent("Test.xcresult")
        var arguments = selection.arguments + ["-derivedDataPath", staging.appendingPathComponent("DerivedData").path,
                                               "-resultBundlePath", bundle.path, "-parallel-testing-enabled", "NO",
                                               "-test-timeouts-enabled", "YES", "CODE_SIGNING_ALLOWED=NO"]
        if let only { arguments += ["-only-testing:" + only] }
        arguments.append("test")
        let result = try LocalTool.run(arguments, at: workspace.root, timeout: Double(timeout), outputLimit: 96_000)
        var summary: TestSummary?
        if FileManager.default.fileExists(atPath: bundle.path),
           let query = try? LocalTool.run(["/usr/bin/xcrun", "xcresulttool", "get", "test-results", "summary",
                                           "--path", bundle.path], at: workspace.root, timeout: 15,
                                          outputLimit: 500_000, stdoutOnly: true) {
            summary = try? query.decode(TestSummary.self, using: "Xcode test result")
        }
        let diagnostics = result.output.components(separatedBy: "\n").filter {
            $0.contains("error:") || $0.contains("warning:") || $0.contains("Executed ")
        }.suffix(40)
        return RuntimeReport(execution: result, summary: summary, diagnostics: Array(diagnostics))
    }
}
