import ArgumentParser
import ForgeCore
import ForgeMCP
import Foundation

extension ReportFormat: ExpressibleByArgument {}
extension Severity: ExpressibleByArgument {}

@main
struct SwiftForge: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "swiftforge",
        abstract: "Local analysis and agent tooling for Apple and Swift projects.",
        version: forgeVersion,
        subcommands: [AuditCommand.self, Review.self, DoctorCommand.self, Check<A11y>.self,
                      Check<Design>.self, Check<Performance>.self, Check<Architecture>.self, Check<Compatibility>.self,
                      Check<Security>.self, Check<Dependencies>.self, Check<Privacy>.self,
                      Check<Localization>.self, Check<Modernize>.self, Context.self, Fix.self, Watch.self,
                      Dashboard.self, Report.self, Benchmark.self, Skills.self, MCP.self, RulesCommand.self, InspectSymbol.self, InspectTargets.self, TestProject.self, Simulators.self]
    )
}

struct ProjectOptions: ParsableArguments {
    @Option(name: [.customLong("project"), .customShort("p")], help: "Directory to analyze. Defaults to the nearest enclosing project.")
    var project: String?

    func workspace() throws -> Workspace { try Workspace(path: project ?? ".", discover: project == nil) }
    func engine() throws -> Engine { try Engine(workspace: workspace()) }
}

struct OutputOptions: ParsableArguments {
    @Option(help: "Report format.")
    var format: ReportFormat = .text
    @Flag(help: "Emit JSON. Overrides --format.")
    var json = false
    @Option(help: "Exit 2 if a finding meets this severity or higher.")
    var failOn: Severity?

    func write(_ audit: Audit) throws {
        print(try Reporting.render(audit, as: json ? .json : format))
        if let failOn, audit.findings.contains(where: { $0.severity.rank >= failOn.rank }) { throw ExitCode(2) }
    }
}

struct AuditCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "audit", abstract: "Analyze a Swift or Xcode project with all enabled static rules.")
    @OptionGroup var location: ProjectOptions
    @OptionGroup var output: OutputOptions

    @OptionGroup var build: BuildOptions
    @Flag(help: "Resolve effective target settings in a trusted project.") var resolved = false

    func run() throws {
        var engine = try location.engine()
        let graph = resolved ? try build.resolve(engine.workspace) : nil
        try output.write(engine.audit(graph: graph))
    }
}

protocol CheckKind {
    static var category: ForgeCore.Category { get }
    static var help: String { get }
}

enum A11y: CheckKind { static let category = ForgeCore.Category.accessibility; static let help = "Find accessibility signals in SwiftUI source." }
enum Design: CheckKind {
    static let category = ForgeCore.Category.design
    static let help = "Review SwiftUI layout, typography and motion patterns."
}
enum Performance: CheckKind { static let category = ForgeCore.Category.performance; static let help = "Identify source-level candidates for performance profiling." }
enum Architecture: CheckKind { static let category = ForgeCore.Category.architecture; static let help = "Inspect structural complexity and project organization." }
enum Compatibility: CheckKind { static let category = ForgeCore.Category.compatibility; static let help = "Check platform-specific code against detected deployment settings." }
enum Security: CheckKind { static let category = ForgeCore.Category.security; static let help = "Review defensive transport and project settings." }
enum Dependencies: CheckKind { static let category = ForgeCore.Category.dependencies; static let help = "Inspect SwiftPM requirements and lockfile pins." }
enum Privacy: CheckKind { static let category = ForgeCore.Category.privacy; static let help = "Check manifest and permission metadata." }
enum Localization: CheckKind { static let category = ForgeCore.Category.localization; static let help = "Inspect string-catalog review states." }
enum Modernize: CheckKind { static let category = ForgeCore.Category.modernize; static let help = "Identify SwiftUI migration candidates." }

struct Check<Kind: CheckKind>: ParsableCommand {
    static var configuration: CommandConfiguration {
        CommandConfiguration(commandName: Kind.category.rawValue, abstract: Kind.help)
    }
    @OptionGroup var location: ProjectOptions
    @OptionGroup var output: OutputOptions

    func run() throws {
        var engine = try location.engine()
        let audit = try engine.audit(category: Kind.category)
        if !output.json && output.format == .text {
            if Kind.category == .dependencies {
                print(audit.project.dependencies.isEmpty ? "No external requirements detected." : audit.project.dependencies.joined(separator: "\n"))
            }
            if Kind.category == .architecture {
                for file in audit.project.sources where !file.symbols.isEmpty {
                    print("\(file.path) · \(file.symbols.count) symbols · \(file.imports.joined(separator: ", "))")
                }
            }
        }
        try output.write(audit)
    }
}

struct Review: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Analyze changed Git files, including untracked sources.")
    @OptionGroup var location: ProjectOptions
    @OptionGroup var output: OutputOptions
    @Option(help: "Compare working-tree files with this Git commit. Defaults to HEAD.")
    var baseline: String?

    func run() throws {
        var engine = try location.engine()
        let paths = try GitReview.paths(in: engine.workspace, baseline: baseline)
        try output.write(engine.audit(only: paths))
    }
}

struct DoctorCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "doctor", abstract: "Probe Xcode, SDKs and project setup. Optionally build a trusted project.")
    @OptionGroup var location: ProjectOptions
    @Flag(help: "Build the selected trusted project and capture diagnostics.")
    var build = false
    @Flag(help: "List available simulator devices.")
    var simulators = false
    @Flag(help: "Emit JSON.")
    var json = false
    @Option(help: "Scheme for an Xcode build.")
    var scheme: String?
    @Option(help: "Xcode destination specifier.")
    var destination: String?
    @Option(help: "Project-relative .xcodeproj or .xcworkspace for an Xcode build.")
    var container: String?

    func run() throws {
        var engine = try location.engine()
        if simulators {
            let result = try Doctor.simulators(in: engine.workspace)
            print(json ? try forgeJSON(result, pretty: true) : result.output)
            if result.status != 0 || result.timedOut { throw ExitCode(3) }
            return
        }
        let report = try Doctor.inspect(engine.audit().project, workspace: engine.workspace, build: build, scheme: scheme,
                                        destination: destination, container: container)
        if json {
            print(try forgeJSON(report, pretty: true))
        } else {
            print("SwiftForge doctor · \(report.project.name)")
            for result in report.environment { print(result.output.trimmingCharacters(in: .newlines)) }
            for note in report.observations { print("• \(note)") }
            if let result = report.build { print(result.output) }
        }
        if let result = report.build, result.status != 0 || result.timedOut { throw ExitCode(3) }
    }
}

struct Context: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Select project symbols and dependency context for a task.")
    @OptionGroup var location: ProjectOptions
    @Argument(help: "Task description or search query.")
    var query: String
    @Option(help: "Approximate token budget, estimated at four UTF-8 bytes per token.")
    var budget = 1_000

    func run() throws {
        var engine = try location.engine()
        print(try forgeJSON(engine.context(query: query, budget: budget), pretty: true))
    }
}

struct InspectSymbol: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "inspect-symbol", abstract: "Inspect SourceKit-LSP symbols in a trusted workspace."
    )
    @OptionGroup var location: ProjectOptions
    @Argument(help: "Project-relative Swift source path.") var path: String
    @Option(help: "One-based line number.") var line: Int
    @Option(help: "One-based UTF-16 column.") var column: Int
    @Flag(help: "Resolve workspace definitions.") var definition = false
    @Flag(help: "Resolve indexed workspace references and definitions.") var references = false
    @Flag(help: "Attach SwiftPM target ownership.") var targets = false
    @Flag(help: "Emit JSON.") var json = false

    func run() throws {
        let workspace = try location.workspace()
        let graph = targets ? try BuildGraph.resolve(workspace: workspace) : nil
        let information = try SourceKit.hover(in: workspace, path: path, line: line, column: column,
                                              navigation: definition, references: references, graph: graph)
        if json {
            print(try forgeJSON(information, pretty: true))
        } else {
            print(information.hover ?? "SourceKit-LSP returned no hover at this position.")
            for site in information.definitions ?? [] { print("Definition  \(site.path):\(site.line):\(site.column)") }
            for site in information.references ?? [] { print("Reference   \(site.path):\(site.line):\(site.column)") }
            if let targets = information.targets, !targets.isEmpty { print("Targets     " + targets.joined(separator: ", ")) }
        }
    }
}

struct Fix: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Preview deterministic fixes or apply safe edits to one named file.")
    @OptionGroup var location: ProjectOptions
    @Option(help: "Project-relative source path.")
    var path: String?
    @Option(help: "Select one finding at this line.")
    var line: Int?
    @Flag(help: "Apply safe fixes to --path. Defaults to preview.")
    var apply = false
    @Flag(help: "Preview changes without writing.")
    var dryRun = false
    @Flag(help: "Emit JSON.")
    var json = false

    func validate() throws {
        if apply && dryRun { throw ValidationError("Choose either --apply or --dry-run.") }
        if apply && path == nil { throw ValidationError("--apply requires --path.") }
        if let line, line < 1 || path == nil { throw ValidationError("--line requires a positive line number and --path.") }
    }

    func run() throws {
        var engine = try location.engine()
        let plan = try engine.fixes(apply: apply, path: path, line: line)
        if json {
            print(try forgeJSON(plan, pretty: true))
        } else {
            for edit in plan.edits { print(edit.diff) }
            print("\(plan.edits.count) safe edits \(apply ? "applied" : "available") · \(plan.reviewRequired.count) recommendations require review")
        }
    }
}

struct Watch: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Refresh static findings when project results change.")
    @OptionGroup var location: ProjectOptions
    @Flag(help: "Emit one JSON object per changed snapshot.")
    var json = false
    @Option(help: "Seconds between scans, from 1 to 60.")
    var interval = 2
    @Flag(help: "Emit one snapshot and exit.")
    var once = false

    func validate() throws {
        guard (1...60).contains(interval) else { throw ValidationError("--interval must be 1–60.") }
    }

    func run() throws {
        var engine = try location.engine()
        var previous: String?
        repeat {
            let audit = try engine.audit()
            let signature = try forgeJSON(audit)
            if signature != previous {
                let text = json ? signature : try Reporting.render(audit, as: .text)
                try FileHandle.standardOutput.write(contentsOf: Data((text + "\n").utf8))
                previous = signature
            }
            if !once { Thread.sleep(forTimeInterval: Double(interval)) }
        } while !once
    }
}

struct Report: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Export an audit or compare it against a previous JSON snapshot.")
    @OptionGroup var location: ProjectOptions
    @OptionGroup var output: OutputOptions
    @Option(help: "Previous SwiftForge audit JSON to compare.")
    var compare: String?

    func run() throws {
        var engine = try location.engine()
        let audit = try engine.audit()
        if let compare {
            let previous = try JSONDecoder().decode(Audit.self, from: Data(contentsOf: URL(fileURLWithPath: compare)))
            guard previous.schemaVersion == audit.schemaVersion, Set(previous.checks) == Set(audit.checks) else {
                throw ValidationError("Snapshots must use the same schema and active rule set.")
            }
            let delta = Comparison(previous: previous, current: audit)
            if output.json || output.format == .json {
                print(try forgeJSON(delta, pretty: true))
            } else {
                guard output.format == .text || output.format == .markdown else {
                    throw ValidationError("Comparison supports text, Markdown and JSON.")
                }
                print("\(delta.introduced.count) introduced · \(delta.resolved.count) resolved · \(delta.unchangedCount) unchanged")
                for finding in delta.introduced { print("+ \(finding.location.path):\(finding.location.line) \(finding.rule.id): \(finding.detail)") }
                for finding in delta.resolved { print("- \(finding.location.path):\(finding.location.line) \(finding.rule.id): \(finding.detail)") }
            }
            if let threshold = output.failOn, delta.introduced.contains(where: { $0.severity.rank >= threshold.rank }) {
                throw ExitCode(2)
            }
        } else {
            try output.write(audit)
        }
    }
}

struct RulesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "rules", abstract: "List the built-in rules and their evidence levels.")
    @Flag(help: "Emit JSON.") var json = false

    func run() throws {
        if json { print(try forgeJSON(Rules.builtIn, pretty: true)) }
        else { for rule in Rules.builtIn { print("\(rule.id) · \(rule.confidence.rawValue) · \(rule.title)") } }
    }
}

struct SkillOptions: ParsableArguments {
    @Option(help: "Path to a trusted Forge Skills catalog.")
    var catalog: String?
    @Flag(help: "Emit JSON.")
    var json = false

    func load() throws -> SkillCatalog { try SkillCatalog(root: catalog) }
}

struct Skills: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List, install and update Forge Skills.", subcommands: [List.self, Install.self, Update.self], defaultSubcommand: List.self)

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List available Forge Skills.")
        @OptionGroup var options: SkillOptions
        func run() throws {
            let skills = try options.load().list()
            if options.json { print(try forgeJSON(skills, pretty: true)) }
            else { for skill in skills { print("\(skill.name) [\(skill.category)]\n  \(skill.description)") } }
        }
    }

    struct Install: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Install all Forge Skills or one named skill.")
        @OptionGroup var options: SkillOptions
        @Argument(help: "Skill name. Omit to install the full collection.") var name: String?
        @Option(help: "Agent Skills directory. Defaults to ~/.agents/skills.") var destination: String?
        func run() throws { try installSkills(options, name: name, destination: destination, update: false) }
    }

    struct Update: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Update managed Forge Skills from this installation's catalog.")
        @OptionGroup var options: SkillOptions
        @Argument(help: "Skill name. Omit to update all managed skills.") var name: String?
        @Option(help: "Agent Skills directory. Defaults to ~/.agents/skills.") var destination: String?
        func run() throws { try installSkills(options, name: name, destination: destination, update: true) }
    }
}

private func installSkills(_ options: SkillOptions, name: String?, destination: String?, update: Bool) throws {
    let path = destination.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".agents/skills")
    let installed = try options.load().install(name, destination: path, update: update)
    print(options.json ? try forgeJSON(installed) : "\(update ? "Updated" : "Installed") \(installed.count) skills in \(path.path)")
}

struct MCP: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Serve ForgeCore tools over MCP.", subcommands: [Start.self])

    struct Start: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Start a root-scoped MCP stdio server.")
        @OptionGroup var location: ProjectOptions
        @Option(help: "Path to a trusted Forge Skills catalog.") var catalog: String?
        @Flag(help: "Enable individually confirmed safe file edits.") var allowWrites = false
        @Flag(help: "Enable individually confirmed builds of this trusted workspace.") var allowBuilds = false

        func run() throws {
            var server = try Server(workspace: location.workspace(), catalogPath: catalog,
                                    allowWrites: allowWrites, allowBuilds: allowBuilds)
            try server.run()
        }
    }
}

