import ArgumentParser
import ForgeCore
import Foundation

struct Benchmark: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Discover local models or run a ForgeBench experiment.",
        discussion: "Finds Benchmarks/run.py relative to the source checkout or installed data directory.",
        subcommands: [Discover.self, Run.self, Compare.self], defaultSubcommand: Discover.self
    )

    struct Discover: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List models exposed through local inference endpoints.")
        @Option(help: "Loopback OpenAI-compatible base URL, ending in /v1.")
        var endpoint: [String] = []
        func run() throws { try launch(["discover"] + endpoint.flatMap { ["--endpoint", $0] }) }
    }

    struct Run: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Run the four benchmark modes with an installed local model.")
        @Option(help: "Exact name of an installed model.") var model: String
        @Option(help: "Loopback OpenAI-compatible base URL.") var endpoint = "http://127.0.0.1:11434/v1"
        @Option(help: "Task ID. Repeat to select multiple tasks.") var task: [String] = []
        @Option(help: "Write measured results to this JSON file.") var output: String?
        @Option(help: "Repeat each task and mode this many times.") var repeatCount = 1
        @Option(help: "Optional provider-specific reasoning effort.") var reasoning: String?
        @Option(help: "Timeout in seconds for each inference request.") var timeout = 50

        func run() throws {
            var arguments = ["run", "--model", model, "--endpoint", endpoint, "--repeat", String(repeatCount), "--timeout", String(timeout)]
            arguments += task.flatMap { ["--task", $0] }
            if let output { arguments += ["--output", output] }
            if let reasoning { arguments += ["--reasoning", reasoning] }
            try launch(arguments)
        }
    }

    struct Compare: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Summarize measured results from one or more ForgeBench runs.")
        @Argument(help: "One or more ForgeBench result files.") var files: [String]
        func run() throws { try launch(["compare"] + files.map { URL(fileURLWithPath: $0).path }) }
    }

    private static func launch(_ arguments: [String]) throws {
        let binary = Bundle.main.executableURL?.resolvingSymlinksInPath()
            ?? URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        let paths = [binary.deletingLastPathComponent().appendingPathComponent("../share/swiftforge/Benchmarks/run.py").path,
                     URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Benchmarks/run.py").path]
        let configured = ProcessInfo.processInfo.environment["SWIFTFORGE_BENCHMARK"]
        guard let script = ((configured.map { [$0] } ?? []) + paths).first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            throw ValidationError("ForgeBench is unavailable. Set SWIFTFORGE_BENCHMARK to Benchmarks/run.py.")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", script, "--swiftforge", binary.path] + arguments
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 { throw ExitCode(process.terminationStatus) }
    }
}
