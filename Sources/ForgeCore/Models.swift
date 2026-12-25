import Foundation

public let forgeVersion = "0.2.0"

public enum Category: String, Codable, CaseIterable, Sendable {
    case quality, design, accessibility, performance, architecture, compatibility, security, dependencies, privacy, localization, modernize
}

public enum Severity: String, Codable, CaseIterable, Sendable {
    case error, warning, note

    public var rank: Int {
        switch self {
        case .error: 3
        case .warning: 2
        case .note: 1
        }
    }
}

public enum Confidence: String, Codable, Sendable {
    case certain, potential, recommendation
}

public struct Rule: Codable, Sendable {
    public let id: String
    public let category: Category
    public let severity: Severity
    public let confidence: Confidence
    public let title: String
    public let explanation: String
    public let reference: String

    public init(_ id: String, _ category: Category, _ severity: Severity, _ confidence: Confidence,
                _ title: String, _ explanation: String, _ reference: String) {
        self.id = id
        self.category = category
        self.severity = severity
        self.confidence = confidence
        self.title = title
        self.explanation = explanation
        self.reference = reference
    }
}

public struct Location: Codable, Hashable, Sendable {
    public let path: String
    public let line: Int

    public init(_ path: String, _ line: Int = 1) {
        self.path = path
        self.line = line
    }
}

public struct Finding: Codable, Sendable {
    public let rule: Rule
    public let severity: Severity
    public let location: Location
    public let detail: String
    public var fingerprint: String { "\(rule.id):\(location.path):\(detail)" }
}

public struct Symbol: Codable, Sendable {
    public let name: String
    public let kind: String
    public let line: Int
    public let branchPoints: Int?
}

public struct SourceFile: Codable, Sendable {
    public let path: String
    public let imports: [String]
    public let symbols: [Symbol]
    public let lines: Int
}

public struct TargetPlatform: Codable, Hashable, Sendable {
    public let name: String
    public let deployment: String?
    public let origin: String
}

public struct Project: Codable, Sendable {
    public let name: String
    public let kinds: [String]
    public let platforms: [TargetPlatform]
    public let configurations: [String]
    public let deviceFamilies: [String]
    public let sdks: [String]
    public let dependencies: [String]
    public let frameworks: [String]
    public let files: [String]
    public let sources: [SourceFile]
    public let truncated: Bool
}

public struct Audit: Codable, Sendable {
    public let schemaVersion: Int
    public let project: Project
    public let checks: [String]
    public let findings: [Finding]
}

public struct Configuration: Codable, Sendable {
    public var exclude: [String] = []
    public var disabledRules: [String] = []
    public var severities: [String: Severity] = [:]
    public var maxFiles: Int = 5_000
    public var maxFileBytes: Int = 512_000
    public var maxBranchPoints: Int = 12
    public var persistentIndex = false

    public init() {}

    enum CodingKeys: String, CodingKey {
        case exclude, disabledRules, severities, maxFiles, maxFileBytes, maxBranchPoints, persistentIndex
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        exclude = try values.decodeIfPresent([String].self, forKey: .exclude) ?? exclude
        disabledRules = try values.decodeIfPresent([String].self, forKey: .disabledRules) ?? disabledRules
        severities = try values.decodeIfPresent([String: Severity].self, forKey: .severities) ?? severities
        maxFiles = try values.decodeIfPresent(Int.self, forKey: .maxFiles) ?? maxFiles
        maxFileBytes = try values.decodeIfPresent(Int.self, forKey: .maxFileBytes) ?? maxFileBytes
        maxBranchPoints = try values.decodeIfPresent(Int.self, forKey: .maxBranchPoints) ?? maxBranchPoints
        persistentIndex = try values.decodeIfPresent(Bool.self, forKey: .persistentIndex) ?? persistentIndex
        guard (1...20_000).contains(maxFiles), (1...2_000_000).contains(maxFileBytes),
              (1...1_000).contains(maxBranchPoints) else {
            throw ForgeError.message("Configuration thresholds are outside their supported ranges.")
        }
    }
}

public enum ForgeError: LocalizedError {
    case message(String)

    public var errorDescription: String? {
        switch self {
        case .message(let value): value
        }
    }
}

public func forgeJSON<T: Encodable>(_ value: T, pretty: Bool = false) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}
