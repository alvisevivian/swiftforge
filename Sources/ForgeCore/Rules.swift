import Foundation

public enum Rules {
    public static let builtIn: [Rule] = [
        Rule("swift.parse", .quality, .error, .certain, "Swift parser reported invalid syntax", "Verify with the project's toolchain. Newer Swift syntax can exceed the parser version shipped with SwiftForge.", "https://github.com/swiftlang/swift-syntax"),
        Rule("style.import-semicolon", .quality, .note, .certain, "Redundant import terminator", "Remove the semicolon when the import occupies its own line.", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/statements/"),
        Rule("quality.duplicate-function", .quality, .note, .potential, "Repeated function body", "Review the shared behavior and ownership before extracting common code.", "https://www.swift.org/documentation/api-design-guidelines/"),
        Rule("a11y.image-button", .accessibility, .warning, .potential, "Image-only button without a nearby label", "Confirm the accessible name with VoiceOver. Prefer a descriptive Label or an explicit accessibility label.", "https://developer.apple.com/documentation/swiftui/view/accessibilitylabel(_:)"),
        Rule("performance.body-work", .performance, .warning, .potential, "Synchronous work in a SwiftUI body", "Measure view recomputation with Instruments. Move blocking reads and reusable transformations out of body where appropriate.", "https://developer.apple.com/documentation/xcode/understanding-and-improving-swiftui-performance"),
        Rule("architecture.branching", .architecture, .note, .recommendation, "Function exceeds the configured branch budget", "Consider isolating decisions with independent inputs and tests. The count is a static indicator.", "https://www.swift.org/documentation/api-design-guidelines/"),
        Rule("platform.observation", .compatibility, .warning, .potential, "Observation use below a detected minimum", "Confirm target membership and availability guards. SwiftUI Observation adoption starts at iOS/iPadOS 17, macOS 14, tvOS 17 and watchOS 10.", "https://developer.apple.com/documentation/swiftui/migrating-from-the-observable-object-protocol-to-the-observable-macro"),
        Rule("platform.framework", .compatibility, .warning, .potential, "Platform-bound framework in a multiplatform project", "Check target membership and conditionally import platform-specific modules in shared targets.", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/statements/#Conditional-Compilation-Block"),
        Rule("security.ats", .security, .warning, .certain, "Broad App Transport Security exception", "Review the need for arbitrary loads and verify transport behavior on the intended platforms.", "https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity"),
        Rule("dependency.branch", .dependencies, .note, .certain, "Package dependency tracks a branch", "Check whether a version requirement better matches your distribution and update policy.", "https://docs.swift.org/package-manager/PackageDescription/PackageDescription.html"),
        Rule("privacy.invalid-manifest", .privacy, .error, .certain, "Privacy manifest cannot be parsed as a dictionary", "Validate the manifest format and review the actual data collection and required-reason API use.", "https://developer.apple.com/documentation/bundleresources/privacy-manifest-files"),
        Rule("privacy.usage-description", .privacy, .warning, .certain, "Empty usage description", "Describe the user-facing purpose of this access and localize the message as required.", "https://developer.apple.com/documentation/bundleresources/information-property-list"),
        Rule("localization.catalog-state", .localization, .note, .certain, "String catalog entries need review", "Review stale strings and incomplete translations in Xcode's string catalog editor.", "https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog"),
        Rule("migration.navigation-view", .modernize, .note, .recommendation, "NavigationView migration candidate", "Compare NavigationStack and NavigationSplitView with your navigation model and deployment targets before migrating.", "https://developer.apple.com/documentation/swiftui/migrating-to-new-navigation-types")
    ] + advanced
}

public struct RuleObservation: Sendable {
    public let line: Int
    public let detail: String

    public init(line: Int, detail: String) {
        self.line = line
        self.detail = detail
    }
}

public struct SourceRule: Sendable {
    public let rule: Rule
    public let check: @Sendable (SourceFile) -> [RuleObservation]

    public init(rule: Rule, check: @escaping @Sendable (SourceFile) -> [RuleObservation]) {
        self.rule = rule
        self.check = check
    }
}

struct Evidence: Codable {
    let id: String
    let line: Int
    let detail: String
    let availability: [String: Int]?

    init(id: String, line: Int, detail: String, availability: [String: Int]? = nil) {
        self.id = id
        self.line = line
        self.detail = detail
        self.availability = availability
    }
}

struct ParsedFile: Codable {
    struct Body: Codable {
        let line: Int
        let tokens: String
    }
    let source: SourceFile
    let evidence: [Evidence]
    let bodies: [Body]
}

public struct SafeEdit: Codable, Sendable {
    public let path: String
    public let line: Int
    public let ruleID: String
    public let safety: String
    public let diff: String
}

public struct FixPlan: Codable, Sendable {
    public let edits: [SafeEdit]
    public let reviewRequired: [Finding]
}
