import ArgumentParser
import ForgeCore
import Foundation

struct BuildOptions: ParsableArguments {
    @Option(help: "Xcode scheme.") var scheme: String?
    @Option(help: "Xcode destination, such as platform=macOS or an installed simulator ID.") var destination: String?
    @Option(help: "Project-relative Xcode project or workspace.") var container: String?
    @Option(help: "Xcode build configuration.") var configuration: String?

    func resolve(_ workspace: Workspace) throws -> BuildGraph {
        try BuildGraph.resolve(workspace: workspace, scheme: scheme, destination: destination,
                               container: container, configuration: configuration)
    }
}

struct InspectTargets: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "inspect-targets",
        abstract: "Resolve targets, source membership and dependencies in a trusted SwiftPM or Xcode project.")
    @OptionGroup var location: ProjectOptions
    @OptionGroup var build: BuildOptions
    @Flag(help: "Emit JSON.") var json = false

    func run() throws {
        let graph = try build.resolve(location.workspace())
        if json {
            print(try forgeJSON(graph, pretty: true))
        } else {
            print("Target graph · \(graph.provider)")
            for target in graph.targets {
                print("\(target.name) [\(target.kind)] · \(target.sources.count) source files")
                if !target.dependencies.isEmpty { print("  targets   \(target.dependencies.joined(separator: ", "))") }
                if !target.productDependencies.isEmpty { print("  products  \(target.productDependencies.joined(separator: ", "))") }
                let platforms = target.platforms.map { [$0.name, $0.deployment].compactMap { $0 }.joined(separator: " ") }
                if !platforms.isEmpty { print("  platforms \(platforms.joined(separator: ", "))") }
            }
            for note in graph.notes { print(note) }
        }
    }
}

struct TestProject: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "test-project",
        abstract: "Run an explicit Xcode scheme on a selected runtime and summarize its result bundle.")
    @OptionGroup var location: ProjectOptions
    @OptionGroup var build: BuildOptions
    @Option(help: "Optional Xcode test identifier.") var only: String?
    @Option(help: "Host-side timeout in seconds (15–600).") var timeout = 120
    @Flag(help: "Emit JSON.") var json = false

    func run() throws {
        guard let scheme = build.scheme, let destination = build.destination else {
            throw ValidationError("Specify --scheme and --destination.")
        }
        let report = try Runtime.test(workspace: location.workspace(), scheme: scheme, destination: destination,
                                      container: build.container, configuration: build.configuration,
                                      only: only, timeout: timeout)
        if json {
            print(try forgeJSON(report, pretty: true))
        } else {
            print(report.diagnostics.joined(separator: "\n"))
            if let summary = report.summary {
                print("\(summary.passedTests ?? 0) passed · \(summary.failedTests ?? 0) failed · \(summary.skippedTests ?? 0) skipped")
            } else {
                print("Xcode did not return a structured test summary.")
            }
        }
        if report.execution.status != 0 || report.execution.timedOut { throw ExitCode(3) }
    }
}


struct Simulators: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List simulator IDs, states, runtimes and availability.")
    @OptionGroup var location: ProjectOptions
    @Flag(help: "Include devices attached to unavailable runtimes.") var includeUnavailable = false
    @Flag(help: "Emit JSON.") var json = false

    func run() throws {
        let devices = try Runtime.simulators(workspace: location.workspace()).filter { includeUnavailable || $0.available }
        if json {
            print(try forgeJSON(devices, pretty: true))
        } else if devices.isEmpty {
            print("No matching simulator devices are available.")
        } else {
            for device in devices {
                print("\(device.name)  \(device.id)  \(device.runtime)  \(device.available ? device.state : "Unavailable")")
            }
        }
    }
}
