import Foundation
import ForgeMCP
import Testing
@testable import ForgeCore

private func withFixture(_ files: [String: String], body: (URL, Workspace) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("swiftforge-tests-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    for (path, text) in files {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }
    try body(root, Workspace(path: root.path, discover: false))
}

@Test func staticAnalysisRespectsSyntaxScopeAndConfiguration() throws {
    try withFixture([
        "Package.swift": """
        import PackageDescription
        let package = Package(name: "Fixture", platforms: [.iOS(.v16), .macOS(.v13), .visionOS(.v1)])
        """,
        "Sources/UI.swift": """
        import SwiftUI;
        // import AppKit
        #if os(macOS)
        import AppKit
        #endif

        @Observable
        final class Model {}
        struct Toolbar: View {
            var body: some View {
                Button {} label: { Image(systemName: "bookmark") }
            }
        }
        """,
        "generated/Unused.swift": "import WatchKit",
        ".swiftforge.json": #"{"disabledRules":["style.import-semicolon"],"severities":{"a11y.image-button":"error"}}"#
    ]) { _, workspace in
        var engine = Engine(workspace: workspace)
        let audit = try engine.audit()
        #expect(Set(audit.project.platforms.map(\.name)) == ["iOS", "macOS", "visionOS"])
        #expect(audit.project.sources.count == 1)
        #expect(audit.findings.map(\.rule.id) == ["a11y.image-button", "platform.observation"])
        #expect(audit.findings.first?.severity == .error)
        let report = try Reporting.render(audit, as: .sarif)
        #expect(report.contains("2.1.0"))
        #expect(report.contains("Sources/UI.swift"))
    }
}

@Test func fixesPreviewAndApplyToOneLinePreserveOtherBytes() throws {
    let original = "import Foundation;\r\nimport SwiftUI; // comment\r\nlet value = \";\"\r\n"
    try withFixture(["File.swift": original]) { root, workspace in
        var engine = Engine(workspace: workspace)
        let plan = try engine.fixes()
        #expect(plan.edits.map(\.line) == [1, 2])
        #expect(try String(contentsOf: root.appendingPathComponent("File.swift"), encoding: .utf8) == original)
        #expect(throws: ForgeError.self) { try engine.fixes(apply: true) }
        let result = try engine.fixes(apply: true, path: "File.swift", line: 2)
        #expect(result.edits.count == 1)
        #expect(workspace.text(at: "File.swift") == "import Foundation;\r\nimport SwiftUI // comment\r\nlet value = \";\"\r\n")
        #expect(try engine.fixes().edits.map(\.line) == [1])
    }
}

@Test func scopedContextExcludesSymlinksAndHonorsBudget() throws {
    try withFixture(["Sources/Theme.swift": "struct Theme {}",
                     "secrets/ThemeToken.swift": "struct ThemeToken {}"]) { root, workspace in
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("Link.swift"),
                                                  withDestinationURL: root.appendingPathComponent("secrets/ThemeToken.swift"))
        var engine = Engine(workspace: workspace)
        let context = try engine.context(query: "Theme", budget: 128)
        #expect(context.matches.map(\.path) == ["Sources/Theme.swift"])
        #expect(context.estimatedTokens <= context.budget)
        #expect(throws: ForgeError.self) { try workspace.url(for: "Link.swift") }
        #expect(throws: ForgeError.self) { try workspace.url(for: "../Other.swift") }
    }
}

@Test func mcpNegotiatesAndGatesMutations() throws {
    try withFixture(["File.swift": "import Foundation;\n"]) { _, workspace in
        var server = Server(workspace: workspace)
        func request(_ body: String, using server: inout Server) throws -> String? {
            try server.respond(to: Data(body.utf8)).map { String(decoding: $0, as: UTF8.self) }
        }
        let early = try request(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#, using: &server)
        #expect(early?.contains("-32002") == true)
        let version = try request(#"{"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"tests","version":"1"}}}"#, using: &server)
        #expect(version?.contains("2025-11-25") == true)
        #expect(try request(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, using: &server) == nil)
        let catalog = try request(#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#, using: &server)
        #expect(catalog?.contains("inspect_project") == true)
        let preview = try request(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"preview_fixes","arguments":{"path":"File.swift"}}}"#, using: &server)
        #expect(preview?.contains("structuredContent") == true)
        let mutation = try request(#"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"apply_fixes","arguments":{"path":"File.swift","confirm":true}}}"#, using: &server)
        #expect(mutation?.contains("\"isError\":true") == true)
        #expect(workspace.text(at: "File.swift") == "import Foundation;\n")
    }
}

@Test func xcodeSettingsInventory() throws {
    try withFixture(["Demo.xcodeproj/project.pbxproj": """
        {
          objects = {
            F00 = {
              isa = XCBuildConfiguration;
              buildSettings = {
                IPHONEOS_DEPLOYMENT_TARGET = 17.2;
                SDKROOT = iphoneos;
                SUPPORTED_PLATFORMS = "iphonesimulator iphoneos";
                TARGETED_DEVICE_FAMILY = "1,2";
                SUPPORTS_MACCATALYST = YES;
              };
              name = "Release";
            };
          };
        }
        """]) { _, workspace in
        var engine = Engine(workspace: workspace)
        let report = try engine.audit()
        #expect(report.project.platforms.contains { $0.name == "iPadOS" && $0.deployment == "17.2" })
        #expect(report.project.platforms.contains { $0.name == "macCatalyst" })
        #expect(report.project.configurations == ["Release"])
        #expect(report.project.sdks == ["iphoneos", "iphonesimulator"])
    }
}

@Test func skillUpdatePreservesLocalAdditionsAndDeclinesEditedSkill() throws {
    let source = "---\nname: example\ndescription: A focused example.\n---\n\nFirst version.\n"
    try withFixture(["skills/engineering/example/SKILL.md": source, "skills/design/.keep": "",
                     "skills/evaluation/.keep": "", "skills/platforms/.keep": ""]) { root, _ in
        let catalog = try SkillCatalog(root: root.appendingPathComponent("skills").path)
        let destination = root.appendingPathComponent("install")
        #expect(try catalog.install("example", destination: destination) == ["example"])
        let extra = destination.appendingPathComponent("example/local-notes.md")
        try "Keep this note.".write(to: extra, atomically: true, encoding: .utf8)
        let newer = source.replacingOccurrences(of: "First version.", with: "Second version.")
        try newer.write(to: root.appendingPathComponent("skills/engineering/example/SKILL.md"),
                        atomically: true, encoding: .utf8)
        #expect(try catalog.install("example", destination: destination, update: true) == ["example"])
        #expect(try String(contentsOf: extra, encoding: .utf8) == "Keep this note.")
        let installed = destination.appendingPathComponent("example/SKILL.md")
        #expect(try String(contentsOf: installed, encoding: .utf8) == newer)
        try "A local edit.".write(to: installed, atomically: true, encoding: .utf8)
        #expect(throws: ForgeError.self) { try catalog.install("example", destination: destination, update: true) }
    }
}

@Test func advancedEvidenceFiltersAndIncrementalIndexInvalidation() throws {
    let source = """
    import SwiftUI
    struct Page: View {
        var body: some View {
            NavigationStack {
                Text(verbatim: "Saved trails").frame(height: 32).onTapGesture {}
            }
        }
    }
    """
    try withFixture([
        "Package.swift": "import PackageDescription\nlet package = Package(name: \"Fixture\", platforms: [.iOS(.v15)])",
        "Sources/Page.swift": source,
        ".swiftforge.json": #"{"persistentIndex":true}"#,
        "Strings.xcstrings": #"{"sourceLanguage":"en","strings":{"Miles %d":{"localizations":{"it":{"stringUnit":{"state":"translated","value":"Miglia %@"}}}}}}"#,
        "PrivacyInfo.xcprivacy": """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>NSPrivacyAccessedAPITypes</key><array><dict>
        <key>NSPrivacyAccessedAPIType</key><string>NSPrivacyAccessedAPICategoryFileTimestamp</string>
        <key>NSPrivacyAccessedAPITypeReasons</key><array/>
        </dict></array></dict></plist>
        """
    ]) { root, workspace in
        var engine = Engine(workspace: workspace)
        let first = try engine.audit()
        let rules = Set(first.findings.map(\.rule.id))
        #expect(rules.isSuperset(of: ["platform.api", "localization.verbatim-text", "design.fixed-text-frame",
                                     "localization.placeholder-mismatch", "privacy.missing-reasons"]))
        let cache = root.appendingPathComponent(".swiftforge/index.json")
        #expect(FileManager.default.fileExists(atPath: cache.path))
        var reopened = Engine(workspace: workspace)
        let second = try reopened.audit()
        #expect(second.findings.map(\.fingerprint) == first.findings.map(\.fingerprint))
        try source.replacingOccurrences(of: "NavigationStack", with: "NavigationView")
            .write(to: root.appendingPathComponent("Sources/Page.swift"), atomically: true, encoding: .utf8)
        let changed = try reopened.audit()
        #expect(changed.findings.contains { $0.rule.id == "migration.navigation-view" })
        #expect(!changed.findings.contains { $0.rule.id == "platform.api" })
    }
}

@Test func newFixesKeepInlineStatementsAndComments() throws {
    let text = """
    let count = [1, 2].count == 0;
    let left = 1; let right = 2
    let label = "value;"; // keep
    """
    try withFixture(["File.swift": text]) { _, workspace in
        var engine = Engine(workspace: workspace)
        let plan = try engine.fixes(apply: true, path: "File.swift")
        #expect(plan.edits.count == 2)
        #expect(workspace.text(at: "File.swift") ==
            "let count = [1, 2].isEmpty\nlet left = 1; let right = 2\nlet label = \"value;\" // keep")
    }
}

@Test func availabilityRespectsMatchingGuardAndChecksElse() throws {
    try withFixture([
        "Package.swift": "import PackageDescription\nlet package = Package(name: \"Fixture\", platforms: [.iOS(.v15)])",
        "Sources/UI.swift": """
        import SwiftUI
        func guarded() {
            if #available(iOS 16, *) {
                _ = NavigationStack {}
            } else {
                _ = NavigationStack {}
            }
        }
        @available(iOS 16, *)
        func newView() { _ = NavigationStack {} }
        """
    ]) { _, workspace in
        var engine = Engine(workspace: workspace)
        let findings = try engine.audit(category: .compatibility).findings
        #expect(findings.filter { $0.rule.id == "platform.api" }.map(\.location.line) == [6])
    }
}

@Test func xcodeJSONProjectWithTrailingCommasIsInventoried() throws {
    try withFixture(["Native.xcodeproj/project.xcproj": """
        {
          "configurations": ["Debug", "Release",],
          "build-settings": {"MACOSX_DEPLOYMENT_TARGET": "14.2",},
          "targets": [{"name": "Native", "dependencies": ["Support",],},],
          "files": [{"path": "Native.swift", "target-membership": ["Native/compile-sources"],},],
        }
        """, "Native.swift": "struct Native {}"]) { _, workspace in
        var engine = Engine(workspace: workspace)
        let audit = try engine.audit()
        #expect(audit.project.kinds == ["Xcode project"])
        #expect(audit.project.platforms.contains { $0.name == "macOS" && $0.deployment == "14.2" })
        #expect(audit.project.configurations == ["Debug", "Release"])
    }
}
