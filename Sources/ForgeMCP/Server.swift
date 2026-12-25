import CoreFoundation
import ForgeCore
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

private struct Tool {
    let name: String
    let description: String
    var category: ForgeCore.Category? = nil
    var parameters: [String: String] = [:]
    var required: [String] = []
    var sideEffect = false
    var output: String = "report"

    var schema: [String: Any] {
        let properties = parameters.mapValues { ["type": $0] }
        let outputType = ["content", "reportText"].contains(output) ? "string" : ["skills", "devices"].contains(output) ? "array" : "object"
        return ["name": name, "description": description,
                "inputSchema": ["type": "object", "properties": properties, "required": required, "additionalProperties": false],
                "outputSchema": ["type": "object", "properties": [output: ["type": outputType]], "required": [output]],
                "annotations": ["readOnlyHint": !sideEffect, "destructiveHint": sideEffect,
                                "idempotentHint": !sideEffect, "openWorldHint": ["build_project", "inspect_symbol", "inspect_targets", "test_project"].contains(name)]]
    }
}

public struct Server {
    private let workspace: Workspace
    private let catalogPath: String?
    private let allowWrites: Bool
    private let allowBuilds: Bool
    private var engine: Engine
    private var pendingInitialization = false
    private var ready = false

    private static let reportParameters = ["path": "string", "limit": "integer", "offset": "integer", "full": "boolean"]

    private static let tools: [Tool] = [
        Tool(name: "inspect_project", description: "Inventory Swift symbols, targets, SDK settings and dependencies.", output: "project"),
        Tool(name: "audit_project", description: "Run built-in static rules. Does not compile or run the project.", parameters: reportParameters),
        Tool(name: "check_accessibility", description: "Identify source-level accessibility candidates.", category: .accessibility, parameters: reportParameters),
        Tool(name: "analyze_architecture", description: "Inspect structural branch signals and source modules.", category: .architecture, parameters: reportParameters),
        Tool(name: "analyze_performance", description: "Identify candidates for profiling.", category: .performance, parameters: reportParameters),
        Tool(name: "inspect_dependencies", description: "Inspect dependency declarations, pins and branch findings.", category: .dependencies, parameters: reportParameters),
        Tool(name: "check_platform_compatibility", description: "Compare source patterns with detected deployment settings.", category: .compatibility, parameters: reportParameters),
        Tool(name: "inspect_privacy", description: "Check privacy and permission metadata.", category: .privacy, parameters: reportParameters),
        Tool(name: "diagnose_build", description: "Inspect project configuration and the installed build tools.", output: "doctor"),
        Tool(name: "review_changes", description: "Run static rules on changed Git files.", parameters: reportParameters.merging(["baseline": "string"]) { old, _ in old }),
        Tool(name: "get_project_context", description: "Select relevant symbols and metadata for a task within an estimated token budget.",
             parameters: ["query": "string", "budget": "integer"], required: ["query"], output: "context"),
        Tool(name: "get_recommendations", description: "Find modernization candidates that warrant review.", category: .modernize, parameters: reportParameters),
        Tool(name: "preview_fixes", description: "Show safe diffs and review-required findings.",
             parameters: ["path": "string", "line": "integer"], output: "fixes"),
        Tool(name: "apply_fixes", description: "Apply safe fixes to a named file after explicit confirmation.",
             parameters: ["path": "string", "line": "integer", "confirm": "boolean"], required: ["path", "confirm"],
             sideEffect: true, output: "fixes"),
        Tool(name: "generate_report", description: "Render a static report as Markdown, JSON, SARIF or text.",
             parameters: ["format": "string"], output: "reportText"),
        Tool(name: "get_skill", description: "Read a named Forge Skill.", parameters: ["name": "string"], required: ["name"], output: "content"),
        Tool(name: "list_skills", description: "List available Forge Skills.", output: "skills"),
        Tool(name: "list_simulators", description: "Enumerate available local Apple simulator devices.", output: "command"),
        Tool(name: "inspect_symbol", description: "Query SourceKit-LSP hover at a symbol in a trusted workspace.",
             parameters: ["path": "string", "line": "integer", "column": "integer", "confirm": "boolean",
                          "definition": "boolean", "references": "boolean", "targets": "boolean"],
             required: ["path", "line", "column", "confirm"], sideEffect: true, output: "symbol"),
        Tool(name: "inspect_simulators", description: "Return simulator IDs, runtimes, states and availability.",
             parameters: ["includeUnavailable": "boolean"], output: "devices"),
        Tool(name: "inspect_targets", description: "Resolve target membership, dependencies and effective settings in a trusted project.",
             parameters: ["confirm": "boolean", "scheme": "string", "destination": "string", "container": "string", "configuration": "string"],
             required: ["confirm"], sideEffect: true, output: "graph"),
        Tool(name: "test_project", description: "Run a trusted Xcode scheme on the selected runtime.",
             parameters: ["confirm": "boolean", "scheme": "string", "destination": "string", "container": "string",
                          "configuration": "string", "only": "string", "timeout": "integer"],
             required: ["confirm", "scheme", "destination"], sideEffect: true, output: "tests"),
        Tool(name: "get_rule", description: "Explain a rule and return its public reference.",
             parameters: ["id": "string"], required: ["id"], output: "rule"),
        Tool(name: "analyze_design", description: "Review SwiftUI layout, typography and motion patterns.",
             category: .design, parameters: reportParameters),
        Tool(name: "build_project", description: "Build a trusted package or Xcode scheme after explicit confirmation.",
             parameters: ["confirm": "boolean", "scheme": "string", "destination": "string", "container": "string"],
             required: ["confirm"], sideEffect: true, output: "doctor")
    ]

    public init(workspace: Workspace, catalogPath: String? = nil, allowWrites: Bool = false, allowBuilds: Bool = false) {
        self.workspace = workspace
        self.catalogPath = catalogPath
        self.allowWrites = allowWrites
        self.allowBuilds = allowBuilds
        engine = Engine(workspace: workspace)
    }

    public mutating func run() throws {
        let input = FileHandle.standardInput
        let output = FileHandle.standardOutput
        var line = Data()
        var overflow = false
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = buffer.withUnsafeMutableBytes { memory in
                read(input.fileDescriptor, memory.baseAddress, memory.count)
            }
            if count == 0 { return }
            if count < 0 {
                if errno == EINTR { continue }
                throw ForgeError.message("Could not read MCP stdio input.")
            }
            for byte in buffer.prefix(count) {
                if byte == 10 {
                    if overflow {
                        try output.write(contentsOf: encode(error(id: NSNull(), code: -32700, message: "Request exceeds 256 KiB.")) + Data([10]))
                    } else if let response = try respond(to: line) {
                        try output.write(contentsOf: response + Data([10]))
                    }
                    line.removeAll(keepingCapacity: true)
                    overflow = false
                } else if line.count < 262_144 {
                    line.append(byte)
                } else {
                    overflow = true
                }
            }
        }
    }

    public mutating func respond(to data: Data) throws -> Data? {
        guard let value = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else {
            return try encode(error(id: NSNull(), code: -32700, message: "Invalid JSON."))
        }
        guard let request = value as? [String: Any], request["jsonrpc"] as? String == "2.0",
              let method = request["method"] as? String else {
            return try encode(error(id: NSNull(), code: -32600, message: "Invalid request."))
        }
        guard let id = request["id"] else {
            if method == "notifications/initialized", pendingInitialization { ready = true }
            return nil
        }
        guard id is String || (id is NSNumber && !(id is NSNull) && !Self.isBoolean(id)) else {
            return try encode(error(id: NSNull(), code: -32600, message: "Invalid request ID."))
        }
        guard request["params"] == nil || request["params"] is [String: Any] else {
            return try encode(error(id: id, code: -32602, message: "Expected an object for params."))
        }
        let params = request["params"] as? [String: Any] ?? [:]
        var result: [String: Any]
        switch method {
        case "initialize":
            guard !pendingInitialization, let version = params["protocolVersion"] as? String,
                  params["capabilities"] is [String: Any], params["clientInfo"] is [String: Any] else {
                return try encode(error(id: id, code: -32602, message: "Invalid initialize parameters or session already initialized."))
            }
            pendingInitialization = true
            let supported = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
            result = ["protocolVersion": supported.contains(version) ? version : supported[0],
                      "capabilities": ["tools": ["listChanged": false]],
                      "serverInfo": ["name": "swiftforge", "version": forgeVersion]]
        case "ping":
            result = [:]
        case "tools/list", "tools/call":
            guard ready else {
                return try encode(error(id: id, code: -32002, message: "Complete MCP initialization first."))
            }
            if method == "tools/list" {
                result = ["tools": Self.tools.map(\.schema)]
            } else {
                guard let name = params["name"] as? String, let tool = Self.tools.first(where: { $0.name == name }),
                      params["arguments"] == nil || params["arguments"] is [String: Any] else {
                    return try encode(error(id: id, code: -32602, message: "Unknown tool or invalid tool call."))
                }
                let arguments = params["arguments"] as? [String: Any] ?? [:]
                do {
                    try validate(arguments, for: tool)
                    let payload = try run(tool, with: arguments)
                    let serialized = try encode(payload)
                    guard serialized.count <= 1_048_576 else {
                        throw ForgeError.message("Tool result exceeds 1 MiB. Narrow the scope or use the CLI.")
                    }
                    result = ["structuredContent": payload,
                              "content": [["type": "text", "text": String(decoding: serialized, as: UTF8.self)]]]
                } catch {
                    result = ["isError": true, "content": [["type": "text", "text": error.localizedDescription]]]
                }
            }
        default:
            return try encode(error(id: id, code: -32601, message: "Unknown method."))
        }
        return try encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private func validate(_ values: [String: Any], for tool: Tool) throws {
        for name in tool.required where values[name] == nil { throw ForgeError.message("Missing argument: \(name)") }
        for (name, value) in values {
            let valid: Bool
            switch tool.parameters[name] {
            case "string": valid = (value as? String).map { !$0.isEmpty && $0.utf8.count <= 4096 } ?? false
            case "integer": valid = value is Int && !Self.isBoolean(value) && (value as? Int ?? -1) >= (name == "offset" ? 0 : 1)
            case "boolean": valid = Self.isBoolean(value)
            default: valid = false
            }
            guard valid else { throw ForgeError.message("Invalid argument: \(name)") }
        }
    }

    private static func isBoolean(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    private mutating func run(_ tool: Tool, with args: [String: Any]) throws -> [String: Any] {
        let path = args["path"] as? String
        let line = args["line"] as? Int
        let category = tool.category
        switch tool.name {
        case "inspect_project":
            return try payload(tool, engine.audit().project)
        case "review_changes":
            let paths = try GitReview.paths(in: workspace, baseline: args["baseline"] as? String)
            let audit = try engine.audit(only: path.map { paths.intersection([$0]) } ?? paths)
            return try report(tool, audit, arguments: args)
        case "get_project_context":
            return try payload(tool, engine.context(query: args["query"] as? String ?? "", budget: args["budget"] as? Int ?? 1_000))
        case "preview_fixes":
            return try payload(tool, engine.fixes(path: path, line: line))
        case "apply_fixes":
            guard allowWrites, args["confirm"] as? Bool == true else {
                throw ForgeError.message("Start the server with --allow-writes and confirm an explicitly reviewed path.")
            }
            return try payload(tool, engine.fixes(apply: true, path: path, line: line))
        case "diagnose_build", "build_project":
            let build = tool.name == "build_project"
            guard !build || (allowBuilds && args["confirm"] as? Bool == true) else {
                throw ForgeError.message("Start the server with --allow-builds and confirm a trusted project.")
            }
            let report = try Doctor.inspect(engine.audit().project, workspace: workspace, build: build, scheme: args["scheme"] as? String,
                                            destination: args["destination"] as? String, container: args["container"] as? String)
            return try payload(tool, report)
        case "inspect_symbol":
            guard allowBuilds, args["confirm"] as? Bool == true,
                  let path, let line, let column = args["column"] as? Int else {
                throw ForgeError.message("Start the server with --allow-builds and confirm a trusted workspace.")
            }
            let graph = args["targets"] as? Bool == true ? try BuildGraph.resolve(workspace: workspace) : nil
            let symbol = try SourceKit.hover(in: workspace, path: path, line: line, column: column,
                navigation: args["definition"] as? Bool == true, references: args["references"] as? Bool == true, graph: graph)
            return try payload(tool, symbol)
        case "inspect_targets", "test_project":
            guard allowBuilds, args["confirm"] as? Bool == true else {
                throw ForgeError.message("Enable --allow-builds and confirm a trusted workspace.")
            }
            let scheme = args["scheme"] as? String
            let destination = args["destination"] as? String
            let container = args["container"] as? String
            let configuration = args["configuration"] as? String
            if tool.name == "inspect_targets" {
                return try payload(tool, BuildGraph.resolve(workspace: workspace, scheme: scheme, destination: destination,
                                                           container: container, configuration: configuration))
            }
            guard let scheme, let destination else { throw ForgeError.message("Select a scheme and destination.") }
            return try payload(tool, Runtime.test(workspace: workspace, scheme: scheme, destination: destination,
                                                  container: container, configuration: configuration, only: args["only"] as? String,
                                                  timeout: args["timeout"] as? Int ?? 120))
        case "get_rule":
            guard let rule = engine.rules.first(where: { $0.id == args["id"] as? String }) else {
                throw ForgeError.message("Unknown rule ID.")
            }
            return try payload(tool, rule)
        case "inspect_simulators":
            let devices = try Runtime.simulators(workspace: workspace)
            return try payload(tool, devices.filter { $0.available || args["includeUnavailable"] as? Bool == true })
        case "list_simulators":
            return try payload(tool, Doctor.simulators(in: workspace))
        case "generate_report":
            let raw = args["format"] as? String ?? "markdown"
            guard let format = ReportFormat(rawValue: raw) else { throw ForgeError.message("Unsupported report format: \(raw)") }
            return try payload(tool, Reporting.render(engine.audit(), as: format))
        case "list_skills":
            return try payload(tool, SkillCatalog(root: catalogPath, near: workspace.root).list())
        case "get_skill":
            return try payload(tool, SkillCatalog(root: catalogPath, near: workspace.root).content(args["name"] as? String ?? ""))
        default:
            let audit = try engine.audit(category: category, only: path.map { [$0] })
            return try report(tool, audit, arguments: args)
        }
    }

    private func report(_ tool: Tool, _ audit: Audit, arguments: [String: Any]) throws -> [String: Any] {
        if arguments["full"] as? Bool == true { return try payload(tool, audit) }
        let limit = min(arguments["limit"] as? Int ?? 20, 100)
        let offset = min(arguments["offset"] as? Int ?? 0, audit.findings.count)
        let selected = audit.findings.dropFirst(offset).prefix(limit)
        let findings: [[String: Any]] = selected.map { finding in
            ["rule": ["id": finding.rule.id, "title": finding.rule.title,
                      "category": finding.rule.category.rawValue, "confidence": finding.rule.confidence.rawValue],
             "severity": finding.severity.rawValue, "location": ["path": finding.location.path, "line": finding.location.line],
             "detail": finding.detail]
        }
        let project: [String: Any] = [
            "name": audit.project.name, "kinds": audit.project.kinds, "fileCount": audit.project.files.count,
            "sourceCount": audit.project.sources.count, "truncated": audit.project.truncated,
            "platforms": try JSONSerialization.jsonObject(with: Data(forgeJSON(audit.project.platforms).utf8))
        ]
        let size = offset + findings.count
        var report: [String: Any] = ["schemaVersion": 2, "project": project, "checks": audit.checks,
                                     "findings": findings, "totalFindings": audit.findings.count, "offset": offset]
        if size < audit.findings.count { report["nextOffset"] = size }
        return [tool.output: report]
    }

    private func payload<T: Encodable>(_ tool: Tool, _ object: T) throws -> [String: Any] {
        let data = Data(try forgeJSON(object).utf8)
        return try [tool.output: JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)]
    }

    private func encode(_ value: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    private func error(id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }
}
