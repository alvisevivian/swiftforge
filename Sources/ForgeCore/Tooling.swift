import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public struct CommandResult: Codable, Sendable {
    public let command: [String]
    public let status: Int32
    public let output: String
    public let timedOut: Bool
    public let truncated: Bool
}

public enum LocalTool {
    public static func run(_ command: [String], at root: URL, timeout: TimeInterval = 10,
                           outputLimit: Int = 192_000, preservePrefix: Bool = false,
                           input: Data? = nil, stdoutOnly: Bool = false) throws -> CommandResult {
        guard let executable = command.first, executable.hasPrefix("/") else {
            throw ForgeError.message("An absolute executable is required.")
        }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("swiftforge-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: temporary) }
        let output = temporary.appendingPathComponent("output")
        try Data().write(to: output)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = Array(command.dropFirst())
        process.currentDirectoryURL = root
        let inputHandle: FileHandle
        if let input {
            let inputURL = temporary.appendingPathComponent("input")
            try input.write(to: inputURL)
            inputHandle = try FileHandle(forReadingFrom: inputURL)
        } else {
            inputHandle = FileHandle.nullDevice
        }
        defer { if input != nil { try? inputHandle.close() } }
        process.standardInput = inputHandle
        process.standardOutput = handle
        process.standardError = stdoutOnly ? FileHandle.nullDevice : handle
        let completed = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in completed.signal() }
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        var timedOut = false
        var forcedTruncation = false
        while completed.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            timedOut = Date() >= deadline
            let size = (try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            forcedTruncation = size > max(1_048_576, outputLimit * 4)
            if timedOut || forcedTruncation {
                process.terminate()
                if completed.wait(timeout: .now() + .milliseconds(500)) == .timedOut {
                    kill(process.processIdentifier, SIGKILL)
                    process.waitUntilExit()
                }
                break
            }
        }
        let reader = try FileHandle(forReadingFrom: output)
        defer { try? reader.close() }
        let length = try reader.seekToEnd()
        let truncated = length > UInt64(outputLimit) || forcedTruncation
        try reader.seek(toOffset: length > UInt64(outputLimit) && !preservePrefix ? length - UInt64(outputLimit) : 0)
        let data = try reader.read(upToCount: outputLimit) ?? Data()
        return CommandResult(command: command, status: process.terminationStatus, output: String(decoding: data, as: UTF8.self),
                             timedOut: timedOut, truncated: truncated)
    }
}

public enum GitReview {
    public static func paths(in workspace: Workspace, baseline: String? = nil) throws -> Set<String> {
        func git(_ arguments: [String]) throws -> CommandResult {
            try LocalTool.run(["/usr/bin/git", "--no-pager", "-c", "core.fsmonitor=false"] + arguments, at: workspace.root)
        }
        let rootResult = try git(["rev-parse", "--show-prefix"])
        guard rootResult.status == 0 else { throw ForgeError.message("Review requires a Git working tree.") }
        let prefix = rootResult.output.trimmingCharacters(in: .newlines)
        let head = try git(["rev-parse", "--verify", "HEAD"])
        let unstaged: CommandResult
        let staged: CommandResult?
        if let baseline {
            let resolved = try git(["rev-parse", "--verify", "--end-of-options", baseline + "^{commit}"])
            guard resolved.status == 0 else { throw ForgeError.message("Unknown Git baseline: \(baseline)") }
            let commit = resolved.output.trimmingCharacters(in: .newlines)
            unstaged = try git(["diff", "--no-ext-diff", "--no-renames", "--name-only", "-z", commit, "--", "."])
            staged = nil
        } else if head.status == 0 {
            unstaged = try git(["diff", "--no-ext-diff", "--no-renames", "--name-only", "-z", "HEAD", "--", "."])
            staged = nil
        } else {
            unstaged = try git(["diff", "--no-ext-diff", "--no-renames", "--name-only", "-z", "--", "."])
            staged = try git(["diff", "--cached", "--no-ext-diff", "--no-renames", "--name-only", "-z", "--", "."])
        }
        let untracked = try git(["ls-files", "--full-name", "--others", "--exclude-standard", "-z", "--", "."])
        let outputs = [unstaged, untracked] + [staged].compactMap { $0 }
        guard outputs.allSatisfy({ $0.status == 0 && !$0.timedOut && !$0.truncated }) else {
            throw ForgeError.message("Git could not enumerate a complete changed-file set.")
        }
        return Set(outputs.flatMap { $0.output.split(separator: "\0") }
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) })
    }
}

public struct DoctorReport: Codable, Sendable {
    public let project: Project
    public let observations: [String]
    public let environment: [CommandResult]
    public let build: CommandResult?
    public let diagnostics: [String]
}

public enum Doctor {
    public static func inspect(_ project: Project, workspace: Workspace, build: Bool = false,
                               scheme: String? = nil, destination: String? = nil, container: String? = nil) throws -> DoctorReport {
        var observations: [String] = []
        var environment: [CommandResult] = []
        var result: CommandResult?
        if project.truncated { observations.append("The static file inventory is partial.") }
        if project.kinds.isEmpty { observations.append("No package, Xcode project or Swift source was detected.") }
        if project.platforms.isEmpty { observations.append("No explicit deployment target was detected.") }
        if project.files.contains(where: { $0.hasSuffix(".entitlements") }) {
            observations.append("Entitlement files are present. Verify their effective assignment and provisioning on signed targets.")
        }
        if project.kinds.contains("Xcode project") {
            observations.append("Check signing with the intended scheme, configuration and destination. Provisioning depends on the selected team and target.")
        }
        #if os(macOS)
        for arguments in [["xcodebuild", "-version"], ["xcodebuild", "-showsdks"], ["swift", "--version"]] {
            if let probe = try? LocalTool.run(["/usr/bin/xcrun"] + arguments, at: workspace.root, timeout: 5) { environment.append(probe) }
        }
        #else
        if let swift = try? swiftExecutable(),
           let probe = try? LocalTool.run([swift, "--version"], at: workspace.root, timeout: 5) { environment.append(probe) }
        #endif
        if build {
            if scheme == nil, container == nil, project.files.contains("Package.swift") {
                #if os(macOS)
                let command = ["/usr/bin/xcrun", "swift"]
                #else
                let command = [try swiftExecutable()]
                #endif
                result = try LocalTool.run(command + ["build", "--skip-update"], at: workspace.root, timeout: 120)
            } else {
                #if os(macOS)
                guard let scheme, !scheme.trimmingCharacters(in: .whitespaces).isEmpty,
                      let destination, !destination.trimmingCharacters(in: .whitespaces).isEmpty else {
                    throw ForgeError.message("Xcode builds require --scheme and --destination.")
                }
                let candidates = project.files.compactMap { path -> String? in
                    if path.hasSuffix(".xcodeproj/project.pbxproj") || path.hasSuffix(".xcworkspace/contents.xcworkspacedata"),
                       !path.contains(".xcodeproj/") || path.hasSuffix("project.pbxproj") {
                        return (path as NSString).deletingLastPathComponent
                    }
                    return nil
                }
                guard let selected = container ?? (candidates.count == 1 ? candidates.first : nil), candidates.contains(selected) else {
                    throw ForgeError.message("Select a detected .xcodeproj or .xcworkspace with --container.")
                }
                let flag = selected.hasSuffix(".xcworkspace") ? "-workspace" : "-project"
                let target = try workspace.url(for: selected).path
                let output = FileManager.default.temporaryDirectory.appendingPathComponent("swiftforge-build-" + UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: output) }
                result = try LocalTool.run(["/usr/bin/xcrun", "xcodebuild", flag, target, "-scheme", scheme,
                                            "-destination", destination, "-derivedDataPath", output.path,
                                            "-disableAutomaticPackageResolution", "CODE_SIGNING_ALLOWED=NO", "build"],
                                           at: workspace.root, timeout: 120)
                #else
                throw ForgeError.message("Xcode builds require macOS and Xcode.")
                #endif
            }
        }
        let diagnostics = result?.output.components(separatedBy: "\n").filter {
            $0.contains("error:") || $0.contains("warning:") || $0.localizedCaseInsensitiveContains("provisioning profile")
        }.suffix(40) ?? []
        return DoctorReport(project: project, observations: observations, environment: environment, build: result,
                            diagnostics: Array(diagnostics))
    }

    public static func simulators(in workspace: Workspace) throws -> CommandResult {
        #if os(macOS)
        return try LocalTool.run(["/usr/bin/xcrun", "simctl", "list", "devices", "available", "-j"],
                                 at: workspace.root, timeout: 15, outputLimit: 256_000)
        #else
        throw ForgeError.message("Simulator enumeration requires macOS and Xcode.")
        #endif
    }

    static func swiftExecutable() throws -> String {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        for folder in path.split(separator: ":") where folder.hasPrefix("/") {
            let executable = String(folder) + "/swift"
            if FileManager.default.isExecutableFile(atPath: executable) { return executable }
        }
        throw ForgeError.message("Swift is unavailable on PATH.")
    }
}
