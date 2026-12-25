import Foundation

public enum ReportFormat: String, CaseIterable, Sendable {
    case text, markdown, json, sarif
}

public struct Comparison: Codable, Sendable {
    public let introduced: [Finding]
    public let resolved: [Finding]
    public let unchangedCount: Int

    public init(previous: Audit, current: Audit) {
        func difference(_ first: [Finding], _ second: [Finding]) -> [Finding] {
            var counts: [String: Int] = [:]
            for finding in second { counts[finding.fingerprint, default: 0] += 1 }
            return first.filter { finding in
                guard counts[finding.fingerprint, default: 0] > 0 else { return true }
                counts[finding.fingerprint, default: 0] -= 1
                return false
            }
        }
        introduced = difference(current.findings, previous.findings)
        resolved = difference(previous.findings, current.findings)
        unchangedCount = current.findings.count - introduced.count
    }
}

public enum Reporting {
    public static func render(_ audit: Audit, as format: ReportFormat) throws -> String {
        switch format {
        case .json: try forgeJSON(audit, pretty: true)
        case .sarif: try sarif(audit)
        case .text: terminal(audit)
        case .markdown: markdown(audit)
        }
    }

    private static func terminal(_ audit: Audit) -> String {
        let project = audit.project
        let platforms = project.platforms.map { [$0.name, $0.deployment].compactMap { $0 }.joined(separator: " ") }
        let scope = project.truncated ? "partial static inventory" : "static analysis"
        let lines = ["SwiftForge · \(project.name)",
                     "\(audit.checks.count) active rules · \(project.sources.count) Swift files · \(scope)",
                     "Targets  \(platforms.isEmpty ? "unspecified" : Set(platforms).sorted().joined(separator: ", "))", ""]
        let findings = audit.findings.map {
            "\($0.location.path):\($0.location.line): \($0.severity.rawValue) [\($0.rule.id)] \($0.rule.title). \($0.detail)"
        }
        return (lines + (findings.isEmpty ? ["No findings in the selected scope."] : findings)).joined(separator: "\n")
    }

    private static func markdown(_ audit: Audit) -> String {
        let rows = audit.findings.map { finding in
            let path = uri(finding.location.path)
            return "- **\(finding.severity.rawValue)** · `\(finding.rule.id)` · [\(linkLabel(finding.location.path)):\(finding.location.line)](\(path)#L\(finding.location.line))\n  \(finding.rule.title). \(linkLabel(finding.detail))\n  \(finding.rule.explanation) [Reference](\(finding.rule.reference))"
        }
        let header = [
            "# SwiftForge — \(linkLabel(audit.project.name))", "",
            "\(audit.checks.count) static rules · \(audit.project.sources.count) Swift files · \(audit.findings.count) findings.", "",
            audit.project.truncated ? "The file inventory is partial." : "Compiler and runtime checks are reported separately.", ""
        ]
        return (header + (rows.isEmpty ? ["No findings in the selected scope."] : rows)).joined(separator: "\n")
    }

    private static func sarif(_ audit: Audit) throws -> String {
        var unique: [String: Rule] = [:]
        for finding in audit.findings { unique[finding.rule.id] = finding.rule }
        let rules: [[String: Any]] = unique.values.sorted { $0.id < $1.id }.map {
            ["id": $0.id, "shortDescription": ["text": $0.title],
             "help": ["text": $0.explanation], "helpUri": $0.reference]
        }
        let results: [[String: Any]] = audit.findings.map { finding in
            ["ruleId": finding.rule.id, "level": finding.severity.rawValue,
             "message": ["text": "\(finding.rule.title). \(finding.detail)"],
             "properties": ["confidence": finding.rule.confidence.rawValue, "category": finding.rule.category.rawValue],
             "locations": [["physicalLocation": ["artifactLocation": ["uri": uri(finding.location.path)],
                                                  "region": ["startLine": finding.location.line]]]]]
        }
        let payload: [String: Any] = [
            "$schema": "https://json.schemastore.org/sarif-2.1.0.json",
            "version": "2.1.0",
            "runs": [["tool": ["driver": ["name": "SwiftForge", "version": forgeVersion, "rules": rules]],
                      "results": results]]
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
    }

    private static func uri(_ path: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~/"))
        return path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path
    }

    private static func linkLabel(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
            .replacingOccurrences(of: "\n", with: " ")
    }
}
