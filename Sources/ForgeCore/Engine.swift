import Foundation

public struct ContextPacket: Codable, Sendable {
    public struct Match: Codable, Sendable {
        public let path: String
        public let imports: [String]
        public let symbols: [Symbol]
        public let relevantRules: [String]
    }

    public let project: String
    public let platforms: [TargetPlatform]
    public let dependencies: [String]
    public let architectureSignals: [String]
    public let matches: [Match]
    public let estimatedTokens: Int
    public let budget: Int
}

public struct Engine {
    public let workspace: Workspace
    public let rules: [Rule]
    private var cache: [String: (text: String, parsed: ParsedFile)] = [:]
    private let extensions: [SourceRule]

    public init(workspace: Workspace, sourceRules: [SourceRule] = []) {
        self.workspace = workspace
        var IDs = Set(Rules.builtIn.map(\.id))
        extensions = sourceRules.filter { IDs.insert($0.rule.id).inserted }
        rules = Rules.builtIn + extensions.map(\.rule)
    }

    public mutating func audit(category: Category? = nil, only paths: Set<String>? = nil,
                               timeout: TimeInterval = 30) throws -> Audit {
        let deadline = Date().addingTimeInterval(timeout)
        let inventory = try workspace.inventory(deadline: deadline)
        let currentSources = Set(inventory.paths.filter { $0.hasSuffix(".swift") && !$0.hasSuffix("/Package.swift") && $0 != "Package.swift" })
        cache = cache.filter { currentSources.contains($0.key) }
        var metadata = ProjectMetadata()
        var sites: [(String, Evidence)] = []
        var sources: [SourceFile] = []
        var bodies: [String: [Location]] = [:]
        var skipped = false
        var indexedBytes = 0

        for path in inventory.paths {
            guard Date() < deadline else { throw ForgeError.message("Project analysis exceeded its time limit.") }
            guard let text = workspace.text(at: path) else {
                skipped = true
                continue
            }
            if currentSources.contains(path) {
                let cached = cache[path]
                let parsed = cached.flatMap { $0.text == text ? $0.parsed : nil }
                    ?? SwiftAnalysis.parse(text, path: path, configuration: workspace.configuration)
                indexedBytes += text.utf8.count
                if indexedBytes <= 16_000_000 {
                    cache[path] = (text, parsed)
                } else {
                    cache.removeValue(forKey: path)
                }
                sources.append(parsed.source)
                sites.append(contentsOf: parsed.evidence.map { (path, $0) })
                for extensionRule in extensions
                    where !workspace.configuration.disabledRules.contains(extensionRule.rule.id) &&
                        (category == nil || category == extensionRule.rule.category) && paths?.contains(path) != false {
                    let observations = extensionRule.check(parsed.source).filter { (1...parsed.source.lines).contains($0.line) }
                    sites.append(contentsOf: observations.map {
                        (path, Evidence(id: extensionRule.rule.id, line: $0.line, detail: $0.detail))
                    })
                }
                for body in parsed.bodies {
                    bodies[body.tokens, default: []].append(Location(path, body.line))
                }
            } else {
                metadata.evidence.removeAll(keepingCapacity: true)
                metadata.inspect(path, text)
                sites.append(contentsOf: metadata.evidence.map { (path, $0) })
            }
        }

        for group in bodies.values where group.count > 1 {
            for location in group {
                let other = group.first { $0 != location } ?? location
                sites.append((location.path, Evidence(id: "quality.duplicate-function", line: location.line,
                                                       detail: "Matching body at \(other.path):\(other.line).")))
            }
        }

        let project = Project(name: workspace.root.lastPathComponent,
                              kinds: metadata.kinds.isEmpty && !sources.isEmpty ? ["Swift sources"] : metadata.kinds.sorted(),
                              platforms: metadata.platforms.sorted { ($0.name, $0.origin, $0.deployment ?? "") < ($1.name, $1.origin, $1.deployment ?? "") },
                              configurations: metadata.configurations.sorted(), deviceFamilies: metadata.families.sorted(),
                              sdks: metadata.sdks.sorted(), dependencies: metadata.dependencies.sorted(),
                              frameworks: metadata.frameworks.union(sources.flatMap(\.imports)).sorted(),
                              files: inventory.paths, sources: sources, truncated: inventory.truncated || skipped)
        var catalog: [String: Rule] = [:]
        for rule in rules where !workspace.configuration.disabledRules.contains(rule.id) && (category == nil || rule.category == category) {
            catalog[rule.id] = rule
        }

        let findings = sites.compactMap { path, site -> Finding? in
            guard let rule = catalog[site.id], paths?.contains(path) != false else { return nil }
            let detail: String
            switch rule.id {
            case "platform.observation":
                let minimum = ["iOS": 17, "iPadOS": 17, "macOS": 14, "watchOS": 10, "tvOS": 17, "macCatalyst": 17]
                let below = project.platforms.filter {
                    guard let version = $0.deployment?.split(separator: ".").first.flatMap({ Int($0) }),
                          let floor = minimum[$0.name] else { return false }
                    return version < floor
                }.map { "\($0.name) \($0.deployment ?? "")" }
                guard !below.isEmpty else { return nil }
                detail = "@Observable with detected deployment settings: \(Set(below).sorted().joined(separator: ", "))."
            case "platform.framework":
                let supported: [String: Set<String>] = ["UIKit": ["iOS", "iPadOS", "tvOS", "visionOS", "macCatalyst"],
                                                        "AppKit": ["macOS"], "WatchKit": ["watchOS"], "TVUIKit": ["tvOS"]]
                let conflicts = Set(project.platforms.map(\.name)).subtracting(supported[site.detail] ?? [])
                guard !conflicts.isEmpty else { return nil }
                detail = "\(site.detail) import may conflict with \(conflicts.sorted().joined(separator: ", "))."
            default:
                detail = site.detail
            }
            return Finding(rule: rule, severity: workspace.configuration.severities[rule.id] ?? rule.severity,
                           location: Location(path, site.line), detail: detail)
        }.sorted {
            (-$0.severity.rank, $0.location.path, $0.location.line, $0.rule.id) <
                (-$1.severity.rank, $1.location.path, $1.location.line, $1.rule.id)
        }
        return Audit(schemaVersion: 1, project: project, checks: catalog.keys.sorted(), findings: findings)
    }

    public mutating func context(query: String, budget: Int = 1_000) throws -> ContextPacket {
        guard (128...8_000).contains(budget) else { throw ForgeError.message("Context budget must be 128–8000 estimated tokens.") }
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ForgeError.message("Provide a task or search query.")
        }
        let audit = try audit()
        let terms = Set(query.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 1 }.map(String.init))
        let byPath = Dictionary(grouping: audit.findings) { $0.location.path }
        let ranked = audit.project.sources.map { file in
            let path = file.path.lowercased()
            let symbols = file.symbols.filter { symbol in terms.contains { symbol.name.lowercased().contains($0) } }
            let importMatches = file.imports.count { terms.contains($0.lowercased()) }
            let findings = byPath[file.path, default: []].filter { finding in
                terms.contains { finding.rule.category.rawValue.contains($0) || finding.rule.id.contains($0) }
            }
            let score = terms.count { path.contains($0) } * 4 + symbols.count * 3 + importMatches * 2 + findings.count
            let match = ContextPacket.Match(path: file.path, imports: Array(file.imports.prefix(12)),
                                            symbols: Array((symbols.isEmpty ? file.symbols : symbols).prefix(12)),
                                            relevantRules: Array(Set(findings.map(\.rule.id)).sorted().prefix(12)))
            return (score, match)
        }.sorted { ($0.0, $1.1.path) > ($1.0, $0.1.path) }
        let layout = Set(audit.project.files.flatMap { $0.split(separator: "/").map(String.init) })
        let signals = ["Features", "Modules", "DesignSystem", "Components", "Services", "Models", "Tests", "Views"]
            .filter { layout.contains($0) }
        var platforms = Array(audit.project.platforms.prefix(8))
        var dependencies = Array(audit.project.dependencies.prefix(8))
        func packet(_ matches: [ContextPacket.Match], estimate: Int) -> ContextPacket {
            ContextPacket(project: audit.project.name, platforms: platforms, dependencies: dependencies,
                          architectureSignals: signals, matches: matches, estimatedTokens: estimate, budget: budget)
        }
        func estimate(_ matches: [ContextPacket.Match]) throws -> Int {
            (try forgeJSON(packet(matches, estimate: budget)).utf8.count + 3) / 4
        }
        while try estimate([]) > budget && (!platforms.isEmpty || !dependencies.isEmpty) {
            if dependencies.isEmpty { platforms.removeLast() } else { dependencies.removeLast() }
        }
        guard try estimate([]) <= budget else { throw ForgeError.message("Context budget is too small for project metadata.") }
        var matches: [ContextPacket.Match] = []
        for (score, match) in ranked.prefix(40) where score > 0 {
            let candidate = matches + [match]
            if try estimate(candidate) <= budget { matches = candidate }
        }
        return try packet(matches, estimate: estimate(matches))
    }

    public mutating func fixes(apply: Bool = false, path: String? = nil, line: Int? = nil) throws -> FixPlan {
        let audit = try audit()
        let eligible = audit.findings.filter {
            $0.rule.id == "style.import-semicolon" && (path == nil || $0.location.path == path) &&
                (line == nil || $0.location.line == line)
        }
        if apply && (path == nil || (line != nil && eligible.count != 1)) {
            throw ForgeError.message("Applying fixes requires an explicit path and a valid line when supplied.")
        }
        let grouped = Dictionary(grouping: eligible, by: { $0.location.path })
        var edits: [SafeEdit] = []
        for file in grouped.keys.sorted() {
            guard let original = cache[file]?.text ?? workspace.text(at: file) else { continue }
            let selected = Set(grouped[file, default: []].map(\.location.line))
            let lines = original.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            let fixes = SwiftAnalysis.importFixes(original).filter { selected.contains($0.line) }
            var bytes = Array(original.utf8)
            for fix in fixes.sorted(by: { $0.offset > $1.offset }) {
                let previous = String(lines[fix.line - 1])
                var replacement = previous
                if let delimiter = replacement.firstIndex(of: ";") { replacement.remove(at: delimiter) }
                edits.append(SafeEdit(path: file, line: fix.line, ruleID: "style.import-semicolon", safety: "safe",
                                      diff: "--- a/\(file)\n+++ b/\(file)\n@@ -\(fix.line),1 +\(fix.line),1 @@\n-\(previous)\n+\(replacement)"))
                bytes.remove(at: fix.offset)
            }
            if apply && !fixes.isEmpty {
                guard workspace.text(at: file) == original else { throw ForgeError.message("File changed during fix: \(file)") }
                try Data(bytes).write(to: workspace.url(for: file), options: .atomic)
            }
        }
        return FixPlan(edits: edits.sorted { ($0.path, $0.line) < ($1.path, $1.line) },
                       reviewRequired: audit.findings.filter { [.modernize, .architecture].contains($0.rule.category) })
    }
}
