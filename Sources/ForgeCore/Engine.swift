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
    private var index: SourceIndex
    private let extensions: [SourceRule]

    public init(workspace: Workspace, sourceRules: [SourceRule] = []) {
        self.workspace = workspace
        index = SourceIndex(workspace: workspace)
        var IDs = Set(Rules.builtIn.map(\.id))
        extensions = sourceRules.filter { IDs.insert($0.rule.id).inserted }
        rules = Rules.builtIn + extensions.map(\.rule)
    }

    public mutating func audit(category: Category? = nil, only paths: Set<String>? = nil,
                               timeout: TimeInterval = 30, graph: BuildGraph? = nil) throws -> Audit {
        let deadline = Date().addingTimeInterval(timeout)
        let inventory = try workspace.inventory(deadline: deadline)
        let currentSources = Set(inventory.paths.filter { $0.hasSuffix(".swift") && !$0.hasSuffix("/Package.swift") && $0 != "Package.swift" })
        index.retain(currentSources)
        var metadata = ProjectMetadata()
        var sites: [(String, Evidence)] = []
        var sources: [SourceFile] = []
        var bodies: [String: [Location]] = [:]
        var skipped = false

        for path in inventory.paths {
            guard Date() < deadline else { throw ForgeError.message("Project analysis exceeded its time limit.") }
            if currentSources.contains(path) {
                guard let parsed = index.parse(path) else {
                    skipped = true
                    continue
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
                guard let text = workspace.text(at: path) else {
                    skipped = true
                    continue
                }
                metadata.evidence.removeAll(keepingCapacity: true)
                metadata.inspect(path, text)
                sites.append(contentsOf: metadata.evidence.map { (path, $0) })
            }
        }

        index.flush()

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

        var resolvedPlatforms: [String: Set<TargetPlatform>] = [:]
        for target in graph?.targets ?? [] {
            for source in target.sources {
                resolvedPlatforms[source, default: []].formUnion(target.platforms)
            }
        }
        let findings = sites.compactMap { path, site -> Finding? in
            guard let rule = catalog[site.id], paths?.contains(path) != false else { return nil }
            let platforms = resolvedPlatforms[path].map(Array.init) ?? project.platforms
            let detail: String
            switch rule.id {
            case "platform.api":
                guard let api = APIFloor.catalog[site.detail] else { return nil }
                let below = platforms.compactMap { platform -> String? in
                    guard let version = platform.deployment, let major = version.split(separator: ".").first.flatMap({ Int($0) }),
                          let floor = api.introduced[platform.name], max(major, site.availability?[platform.name] ?? 0) < floor else { return nil }
                    return "\(platform.name) \(version) requires \(floor)+"
                }
                guard !below.isEmpty else { return nil }
                detail = "\(api.name): \(Set(below).sorted().joined(separator: ", "))."
            case "platform.observation":
                let minimum = ["iOS": 17, "iPadOS": 17, "macOS": 14, "watchOS": 10, "tvOS": 17, "macCatalyst": 17]
                let below = platforms.filter {
                    guard let version = $0.deployment?.split(separator: ".").first.flatMap({ Int($0) }),
                          let floor = minimum[$0.name] else { return false }
                    return max(version, site.availability?[$0.name] ?? 0) < floor
                }.map { "\($0.name) \($0.deployment ?? "")" }
                guard !below.isEmpty else { return nil }
                detail = "@Observable with detected deployment settings: \(Set(below).sorted().joined(separator: ", "))."
            case "platform.framework":
                let supported: [String: Set<String>] = ["UIKit": ["iOS", "iPadOS", "tvOS", "visionOS", "macCatalyst"],
                                                        "AppKit": ["macOS"], "WatchKit": ["watchOS"], "TVUIKit": ["tvOS"]]
                let conflicts = Set(platforms.map(\.name)).subtracting(supported[site.detail] ?? [])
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
        let stopWords: Set<String> = ["the", "and", "for", "with", "what", "from", "this", "can", "where", "into", "about"]
        let terms = Set(Self.contextTerms(query).filter { $0.count > 1 && !stopWords.contains($0) })
        let byPath = Dictionary(grouping: audit.findings) { $0.location.path }
        let ranked = audit.project.sources.map { file in
            let path = file.path.lowercased()
            let pathTerms = Set(Self.contextTerms(file.path))
            let symbols = file.symbols.filter { symbol in
                !terms.isDisjoint(with: Self.contextTerms(symbol.name)) || terms.contains(symbol.name.lowercased())
            }
            let importMatches = file.imports.count { terms.contains($0.lowercased()) }
            let findings = byPath[file.path, default: []].filter { finding in
                terms.contains { finding.rule.category.rawValue.contains($0) || finding.rule.id.contains($0) }
            }
            let score = terms.count { pathTerms.contains($0) } * 5 + terms.count { path.contains($0) }
                + min(symbols.count, 8) * 3 + importMatches * 2 + min(findings.count, 6)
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

    private static func contextTerms(_ text: String) -> [String] {
        let separated = text.replacingOccurrences(of: #"([a-z0-9])([A-Z])"#, with: "$1 $2", options: .regularExpression)
        let words = separated.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words + text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    public mutating func fixes(apply: Bool = false, path: String? = nil, line: Int? = nil,
                               snapshot: Audit? = nil) throws -> FixPlan {
        let audit = try (!apply ? snapshot : nil) ?? audit()
        let editable = Set(["style.import-semicolon", "style.statement-semicolon", "migration.empty-array-check"])
        let eligible = audit.findings.filter {
            editable.contains($0.rule.id) && (path == nil || $0.location.path == path) &&
                (line == nil || $0.location.line == line)
        }
        if apply {
            guard let path, !eligible.isEmpty else { throw ForgeError.message("Select a path containing an applicable edit.") }
            _ = try workspace.url(for: path)
        }
        let grouped = Dictionary(grouping: eligible, by: { $0.location.path })
        var edits: [SafeEdit] = []
        for file in grouped.keys.sorted() {
            guard let original = workspace.text(at: file) else { continue }
            let selected = Set(grouped[file, default: []].map { "\($0.location.line):\($0.rule.id)" })
            let fixes = SwiftAnalysis.safeEdits(original).filter { selected.contains("\($0.line):\($0.ruleID)") }
            let groups = Dictionary(grouping: fixes, by: \.line)
            let originalBytes = Array(original.utf8)
            var bytes = originalBytes
            for (line, group) in groups.sorted(by: { $0.key > $1.key }) {
                guard let first = group.min(by: { $0.start < $1.start }) else { continue }
                if apply && self.isAmbiguous(group) {
                    throw ForgeError.message("Overlapping edits require review at \(file):\(line).")
                }
                guard !self.isAmbiguous(group) else { continue }
                let head = originalBytes[..<first.start].lastIndex(where: { $0 == 10 || $0 == 13 }).map { $0 + 1 } ?? 0
                let tail = originalBytes[first.start...].firstIndex(where: { $0 == 10 || $0 == 13 }) ?? originalBytes.count
                var lineBytes = Array(originalBytes[head..<tail])
                for fix in group.sorted(by: { $0.start > $1.start }) {
                    lineBytes.replaceSubrange((fix.start - head)..<(fix.end - head), with: fix.replacement.utf8)
                    bytes.replaceSubrange(fix.start..<fix.end, with: fix.replacement.utf8)
                }
                let previous = String(decoding: originalBytes[head..<tail], as: UTF8.self)
                let replacement = String(decoding: lineBytes, as: UTF8.self)
                edits.append(SafeEdit(path: file, line: line, ruleID: first.ruleID, safety: "safe",
                                      diff: "--- a/\(file)\n+++ b/\(file)\n@@ -\(line),1 +\(line),1 @@\n-\(previous)\n+\(replacement)"))
            }
            if apply && bytes != originalBytes {
                guard workspace.text(at: file) == original else { throw ForgeError.message("File changed during fix: \(file)") }
                try Data(bytes).write(to: workspace.url(for: file), options: .atomic)
            }
        }
        return FixPlan(edits: edits.sorted { ($0.path, $0.line) < ($1.path, $1.line) },
                       reviewRequired: audit.findings.filter {
                           !editable.contains($0.rule.id) && [.modernize, .architecture].contains($0.rule.category)
                       })
    }

    private func isAmbiguous(_ group: [SourceEdit]) -> Bool {
        let sorted = group.sorted { $0.start < $1.start }
        return zip(sorted, sorted.dropFirst()).contains { $0.end > $1.start }
    }
}
