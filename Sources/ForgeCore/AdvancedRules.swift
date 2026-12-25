import Foundation
import SwiftSyntax

extension Rules {
    static let advanced: [Rule] = [
        Rule("a11y.tap-control", .accessibility, .warning, .potential, "View gesture may lack control semantics", "Verify keyboard and assistive activation. Use a Button for ordinary actions or provide an equivalent accessibility action.", "https://developer.apple.com/documentation/swiftui/button"),
        Rule("a11y.hidden-action", .accessibility, .warning, .potential, "Interactive control hidden from accessibility", "Verify that an accessible equivalent exposes the same action and state.", "https://developer.apple.com/documentation/swiftui/view/accessibilityhidden(_:)"),
        Rule("a11y.empty-label", .accessibility, .warning, .certain, "Empty accessibility label literal", "Use a descriptive label or let the control supply its default accessible name.", "https://developer.apple.com/documentation/swiftui/view/accessibilitylabel(_:)"),
        Rule("design.fixed-font", .design, .note, .recommendation, "Fixed-size system font", "Consider a semantic text style and verify Dynamic Type at accessibility sizes.", "https://developer.apple.com/design/human-interface-guidelines/typography"),
        Rule("design.fixed-text-frame", .design, .note, .potential, "Text is constrained to a fixed height", "Verify large text, wrapping and longer translations. Prefer flexible layout where the content can grow.", "https://developer.apple.com/design/human-interface-guidelines/layout"),
        Rule("design.infinite-motion", .design, .note, .potential, "Repeating animation needs a motion review", "Verify that Reduce Motion has a meaningful path and that the animation stops when the activity ends.", "https://developer.apple.com/design/human-interface-guidelines/motion"),
        Rule("performance.unstable-identity", .performance, .warning, .potential, "List identity computed during rendering", "Use a stable identifier derived from the underlying item to avoid resetting row state.", "https://developer.apple.com/videos/play/wwdc2021/10022/"),
        Rule("performance.blocking-sleep", .performance, .warning, .potential, "Thread sleep inside an async function", "Use cancellation-aware asynchronous suspension when appropriate.", "https://developer.apple.com/documentation/swift/task/sleep(for:tolerance:clock:)"),
        Rule("architecture.detached-task", .architecture, .note, .potential, "Detached task has independent lifetime", "Check cancellation, lifetime ownership and Sendable captures. Prefer structured work when it shares the caller's lifetime.", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/concurrency/"),
        Rule("architecture.network-in-view", .architecture, .note, .potential, "SwiftUI body contains direct network access", "Move request policy to an injectable service when the view owns transport behavior.", "https://developer.apple.com/documentation/foundation/urlsession"),
        Rule("security.cleartext-url", .security, .warning, .potential, "Explicit cleartext network URL", "Use HTTPS for production endpoints and justify exceptions for local development.", "https://developer.apple.com/documentation/security/preventing-insecure-network-connections"),
        Rule("security.ats-domain", .security, .warning, .certain, "Domain explicitly allows insecure HTTP", "Review the scope of the exception and whether HTTPS can be required.", "https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity"),
        Rule("security.debug-entitlement", .security, .warning, .potential, "Debug entitlement enabled in source", "Verify the signed distribution product does not carry an unintended debugging entitlement.", "https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.get-task-allow"),
        Rule("privacy.public-log", .privacy, .warning, .potential, "Explicit public log interpolation", "Verify that the interpolated expression contains no personal or sensitive data.", "https://developer.apple.com/documentation/os/logger"),
        Rule("privacy.missing-reasons", .privacy, .warning, .certain, "Declared accessed API lacks reasons", "Check the declared API category and its approved reasons in Apple’s privacy manifest reference.", "https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api"),
        Rule("privacy.tracking-inconsistent", .privacy, .warning, .certain, "Tracking domains lack an affirmative tracking declaration", "Check the privacy manifest against the app's actual tracking behavior and consent flow.", "https://developer.apple.com/documentation/bundleresources/privacy-manifest-files"),
        Rule("localization.catalog-invalid", .localization, .error, .certain, "Invalid string catalog structure", "Check the source language and strings object before importing or editing translations.", "https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog"),
        Rule("localization.placeholder-mismatch", .localization, .warning, .potential, "Translation format arguments differ", "Check the argument types and positional indices in the translated string.", "https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/Strings/Articles/formatSpecifiers.html"),
        Rule("localization.verbatim-text", .localization, .note, .potential, "Verbatim user-interface text literal", "Localize user-facing prose unless the literal is deliberately language-independent.", "https://developer.apple.com/documentation/swiftui/text/init(verbatim:)"),
        Rule("quality.forced-try", .quality, .warning, .potential, "Forced try terminates on error", "Handle the error or document the invariant that makes the failure impossible.", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/errorhandling/"),
        Rule("quality.forced-cast", .quality, .warning, .potential, "Forced cast terminates on mismatch", "Prefer a checked cast when input types may vary.", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/typecasting/"),
        Rule("quality.empty-catch", .quality, .warning, .potential, "Empty catch discards an error", "Make intentionally ignored failures explicit or preserve enough information to diagnose unexpected errors.", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/errorhandling/"),
        Rule("migration.foreground-color", .modernize, .note, .recommendation, "Review foreground styling", "Consider foregroundStyle when the deployment range and intended rendering support it.", "https://developer.apple.com/documentation/swiftui/view/foregroundstyle(_:)"),
        Rule("migration.legacy-animation", .modernize, .note, .recommendation, "Unscoped SwiftUI animation", "Use a value-scoped animation or an explicit transaction and verify interrupted transitions.", "https://developer.apple.com/documentation/swiftui/view/animation(_:value:)"),
        Rule("migration.empty-array-check", .modernize, .note, .certain, "Use isEmpty on an array literal", "Replace the literal's count comparison with the equivalent isEmpty expression.", "https://developer.apple.com/documentation/swift/array/isempty"),
        Rule("style.statement-semicolon", .quality, .note, .certain, "Redundant Swift declaration terminator", "Remove the final semicolon from a standalone declaration.", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/statements/"),
        Rule("platform.api", .compatibility, .warning, .potential, "SwiftUI API exceeds detected deployment", "Check target membership and an availability guard or choose an older supported implementation.", "https://developer.apple.com/documentation/swiftui")
    ]
}

struct APIFloor: Codable {
    let name: String
    let introduced: [String: Int]

    static let catalog: [String: APIFloor] = [
        "NavigationStack": api("NavigationStack", 16, 13, 9, 16),
        "NavigationSplitView": api("NavigationSplitView", 16, 13, 9, 16),
        "ViewThatFits": api("ViewThatFits", 16, 13, 9, 16),
        "ContentUnavailableView": api("ContentUnavailableView", 17, 14, 10, 17),
        "PhaseAnimator": api("PhaseAnimator", 17, 14, 10, 17),
        "KeyframeAnimator": api("KeyframeAnimator", 17, 14, 10, 17),
        "sensoryFeedback": api("sensoryFeedback", 17, 14, 10, 17),
        "containerRelativeFrame": api("containerRelativeFrame", 17, 14, 10, 17),
        "scrollTargetLayout": api("scrollTargetLayout", 17, 14, 10, 17)
    ]

    private static func api(_ name: String, _ phone: Int, _ mac: Int, _ watch: Int, _ tv: Int) -> APIFloor {
        APIFloor(name: name, introduced: ["iOS": phone, "iPadOS": phone, "macCatalyst": phone,
                                         "macOS": mac, "watchOS": watch, "tvOS": tv, "visionOS": 1])
    }
}
