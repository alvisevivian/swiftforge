import Foundation
import SwiftParser
import SwiftSyntax

private final class Collector: SyntaxVisitor {
    let locations: SourceLocationConverter
    let file: String
    let branchBudget: Int
    var imports: [String] = []
    var symbols: [Symbol] = []
    var evidence: [Evidence] = []
    var arrayEdits: [SourceEdit] = []
    var bodies: [ParsedFile.Body] = []

    init(file: String, tree: SourceFileSyntax, branchBudget: Int) {
        self.file = file
        self.branchBudget = branchBudget
        locations = SourceLocationConverter(fileName: file, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
        if let module = node.path.first?.name.text {
            imports.append(module)
            if ["UIKit", "AppKit", "WatchKit", "TVUIKit"].contains(module),
               !Syntax(node).ancestorsContainConditional {
                add("platform.framework", node, module)
            }
        }
        return .skipChildren
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        symbol(node.name.text, "struct", node)
        return .visitChildren
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        symbol(node.name.text, "class", node)
        return .visitChildren
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        symbol(node.name.text, "actor", node)
        return .visitChildren
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        symbol(node.name.text, "enum", node)
        return .visitChildren
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        symbol(node.name.text, "protocol", node)
        return .visitChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let tokens = node.body?.tokens(viewMode: .sourceAccurate).map(\.text) ?? []
        let decisions: Set<String> = ["if", "else", "guard", "for", "while", "case", "catch", "&&", "||", "??"]
        let count = tokens.count(where: { decisions.contains($0) })
        symbols.append(Symbol(name: node.name.text, kind: "func", line: line(node), branchPoints: count))
        if count > branchBudget {
            add("architecture.branching", node, "\(node.name.text) has \(count) branch tokens (limit \(branchBudget)).")
        }
        if tokens.count >= 25 {
            var fingerprint: UInt64 = 14_695_981_039_346_656_037
            for byte in tokens.joined(separator: "\u{1F}").utf8 {
                fingerprint = (fingerprint ^ UInt64(byte)) &* 1_099_511_628_211
            }
            bodies.append(.init(line: line(node), tokens: "\(tokens.count):\(fingerprint)"))
        }
        return .visitChildren
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for binding in node.bindings where binding.pattern.trimmedDescription == "body" {
            let tokens = Set(binding.accessorBlock?.tokens(viewMode: .sourceAccurate).map(\.text) ?? [])
            let candidates = tokens.intersection(["contentsOf", "sorted", "FileManager"])
            if tokens.contains("URLSession") && tokens.contains("shared") {
                add("architecture.network-in-view", binding, "URLSession.shared in a body accessor.")
            }
            if !candidates.isEmpty {
                add("performance.body-work", binding, candidates.sorted().joined(separator: ", "))
            }
        }
        return .visitChildren
    }

    override func visit(_ node: AttributeSyntax) -> SyntaxVisitorContinueKind {
        if node.attributeName.trimmedDescription == "Observable" {
            add("platform.observation", node, "@Observable", availability: Syntax(node).availabilityFloors)
        }
        return .visitChildren
    }

    override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
        if node.questionOrExclamationMark?.text == "!" {
            add("quality.forced-try", node, "Forced try expression.")
        }
        return .visitChildren
    }

    override func visit(_ node: AsExprSyntax) -> SyntaxVisitorContinueKind {
        if node.questionOrExclamationMark?.text == "!" {
            add("quality.forced-cast", node, "Forced cast expression.")
        }
        return .visitChildren
    }

    override func visit(_ node: CatchClauseSyntax) -> SyntaxVisitorContinueKind {
        if node.body.statements.isEmpty { add("quality.empty-catch", node, "Catch body contains no statements.") }
        return .visitChildren
    }

    override func visit(_ node: ExpressionSegmentSyntax) -> SyntaxVisitorContinueKind {
        if node.expressions.contains(where: { $0.label?.text == "privacy" && $0.expression.trimmedDescription == ".public" }) {
            add("privacy.public-log", node, "An interpolation explicitly selects public privacy.")
        }
        return .visitChildren
    }

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        let expressions = Array(node.elements)
        guard expressions.count == 3, let member = expressions[0].as(MemberAccessExprSyntax.self),
              let array = member.base?.as(ArrayExprSyntax.self), member.declName.baseName.text == "count",
              expressions[1].as(BinaryOperatorExprSyntax.self)?.operator.text == "==",
              expressions[2].as(IntegerLiteralExprSyntax.self)?.literal.text == "0",
              !array.elements.isEmpty, array.elements.allSatisfy({ $0.expression.is(IntegerLiteralExprSyntax.self) }),
              !Syntax(node).ancestorsContainConditional,
              !node.trimmedDescription.contains("/"),
              !node.trimmedDescription.contains(where: \.isNewline)
        else { return .visitChildren }
        let start = node.positionAfterSkippingLeadingTrivia.utf8Offset
        let end = node.endPositionBeforeTrailingTrivia.utf8Offset
        arrayEdits.append(SourceEdit(ruleID: "migration.empty-array-check", line: line(node),
                                     start: start, end: end, replacement: "\(array.trimmedDescription).isEmpty"))
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        let callee = node.calledExpression.trimmedDescription
        let member = node.calledExpression.as(MemberAccessExprSyntax.self)
        let name = member?.declName.baseName.text ?? callee
        let receiver = member?.base?.trimmedDescription ?? ""
        let first = node.arguments.first
        let literal = first?.expression.as(StringLiteralExprSyntax.self)
        let value = literal?.segments.count == 1
            ? literal?.segments.first?.as(StringSegmentSyntax.self)?.content.text : nil
        if let floor = APIFloor.catalog[name],
           (receiver.isEmpty || receiver == "SwiftUI" || name.first?.isLowercase == true) {
            add("platform.api", node, floor.name, availability: Syntax(node).availabilityFloors)
        }
        switch name {
        case "onTapGesture" where receiver.hasPrefix("Text(") || receiver.hasPrefix("Image("):
            add("a11y.tap-control", node, "Tap gesture on a text or image view.")
        case "accessibilityHidden" where first?.expression.trimmedDescription == "true" &&
            ["Button", "Toggle", "Slider", "NavigationLink"].contains(where: { receiver.hasPrefix($0 + "(") || receiver.hasPrefix($0 + " {") }):
            add("a11y.hidden-action", node, "Control explicitly hidden from assistive technology.")
        case "accessibilityLabel" where literal?.segments.isEmpty == true || value == "":
            add("a11y.empty-label", node, "An explicit label literal is empty.")
        case "system" where first?.label?.text == "size":
            add("design.fixed-font", node, "Font uses a fixed system size.")
        case "frame" where receiver.hasPrefix("Text(") && node.arguments.contains(where: {
            $0.label?.text == "height" && ($0.expression.is(IntegerLiteralExprSyntax.self) || $0.expression.is(FloatLiteralExprSyntax.self))
        }):
            add("design.fixed-text-frame", node, "Text frame sets a literal height.")
        case "repeatForever":
            add("design.infinite-motion", node, "Animation uses repeatForever.")
        case "id" where first?.expression.trimmedDescription == "UUID()":
            add("performance.unstable-identity", node, "A fresh UUID is used as view identity.")
        case "sleep" where receiver == "Thread" && Syntax(node).insideAsyncFunction:
            add("performance.blocking-sleep", node, "Thread.sleep in an async function.")
        case "detached" where receiver == "Task":
            add("architecture.detached-task", node, "Task.detached call.")
        case "URL" where first?.label?.text == "string":
            if let value, let url = URL(string: value), url.scheme?.lowercased() == "http",
               let host = url.host, !["localhost", "127.0.0.1", "::1", "[::1]"].contains(host.lowercased()) {
                add("security.cleartext-url", node, "A URL initializer uses a cleartext scheme.")
            }
        case "Text" where first?.label?.text == "verbatim" && value?.contains(where: \.isLetter) == true:
            add("localization.verbatim-text", node, "Text(verbatim:) receives a prose literal.")
        case "foregroundColor":
            add("migration.foreground-color", node, "foregroundColor modifier.")
        case "animation" where node.arguments.count == 1 && first?.label == nil:
            add("migration.legacy-animation", node, "animation modifier has no value argument.")
        default:
            break
        }
        switch callee {
        case "NavigationView", "SwiftUI.NavigationView":
            add("migration.navigation-view", node, "NavigationView")
        case "Button", "SwiftUI.Button":
            let label = node.additionalTrailingClosures.first(where: { $0.label.text == "label" })?.closure
                ?? node.arguments.first(where: { $0.label?.text == "label" })?.expression.as(ClosureExprSyntax.self)
            if let label, label.statements.count == 1,
               let image = label.statements.first?.item.as(FunctionCallExprSyntax.self),
               ["Image", "SwiftUI.Image"].contains(image.calledExpression.trimmedDescription) {
                if !hasAccessibilityLabel(in: ExprSyntax(node)) {
                    add("a11y.image-button", node, "Button label closure contains a single Image call.")
                }
            }
        default:
            break
        }
        return .visitChildren
    }

    private func hasAccessibilityLabel(in expression: ExprSyntax) -> Bool {
        var current = expression
        while let member = current.parent?.as(MemberAccessExprSyntax.self), member.base?.id == current.id,
              let modifier = member.parent?.as(FunctionCallExprSyntax.self), modifier.calledExpression.id == member.id {
            if member.declName.baseName.text == "accessibilityLabel" { return true }
            current = ExprSyntax(modifier)
        }
        return false
    }

    func line(_ node: some SyntaxProtocol) -> Int {
        locations.location(for: node.positionAfterSkippingLeadingTrivia).line
    }

    func add(_ id: String, _ node: some SyntaxProtocol, _ detail: String, availability: [String: Int]? = nil) {
        evidence.append(Evidence(id: id, line: line(node), detail: detail, availability: availability))
    }

    private func symbol(_ name: String, _ kind: String, _ node: some SyntaxProtocol) {
        symbols.append(Symbol(name: name, kind: kind, line: line(node), branchPoints: nil))
    }
}

private extension Syntax {
    var insideAsyncFunction: Bool {
        sequence(first: parent, next: { $0?.parent }).compactMap { $0?.as(FunctionDeclSyntax.self) }
            .first?.signature.effectSpecifiers?.asyncSpecifier != nil
    }

    var availabilityFloors: [String: Int] {
        var floors: [String: Int] = [:]
        func merge(_ text: String) {
            for match in text.captures(#"\b(iOS|macOS|watchOS|tvOS|visionOS|macCatalyst)\s+(\d+)(?:\.\d+)*\b"#) {
                guard let version = Int(match[1]) else { continue }
                floors[match[0]] = max(floors[match[0], default: 0], version)
                if match[0] == "iOS" {
                    floors["iPadOS"] = max(floors["iPadOS", default: 0], version)
                    floors["macCatalyst"] = max(floors["macCatalyst", default: 0], version)
                }
            }
        }
        func mergeConditions(_ conditions: ConditionElementListSyntax) {
            for condition in conditions {
                if let available = condition.condition.as(AvailabilityConditionSyntax.self),
                   available.trimmedDescription.hasPrefix("#available(") {
                    merge(available.trimmedDescription)
                }
            }
        }
        var current = parent
        while let node = current {
            if let condition = node.as(IfExprSyntax.self),
               condition.body.position <= position, condition.body.endPosition > position {
                mergeConditions(condition.conditions)
            }
            if let block = node.as(CodeBlockSyntax.self) {
                for item in block.statements.prefix(while: { $0.endPosition <= position }) {
                    if let guardStatement = item.item.as(GuardStmtSyntax.self) { mergeConditions(guardStatement.conditions) }
                }
            }
            let attributes = node.as(FunctionDeclSyntax.self)?.attributes ?? node.as(StructDeclSyntax.self)?.attributes
                ?? node.as(ClassDeclSyntax.self)?.attributes ?? node.as(VariableDeclSyntax.self)?.attributes
                ?? node.as(ExtensionDeclSyntax.self)?.attributes ?? node.as(EnumDeclSyntax.self)?.attributes
            for attribute in attributes ?? [] {
                if let declaration = attribute.as(AttributeSyntax.self),
                   declaration.attributeName.trimmedDescription == "available" {
                    merge(declaration.trimmedDescription)
                }
            }
            current = node.parent
        }
        return floors
    }

    var ancestorsContainConditional: Bool {
        var current = parent
        while let node = current {
            if node.is(IfConfigDeclSyntax.self) { return true }
            current = node.parent
        }
        return false
    }
}

struct SourceEdit {
    let ruleID: String
    let line: Int
    let start: Int
    let end: Int
    let replacement: String
}

enum SwiftAnalysis {
    static func parse(_ text: String, path: String, configuration: Configuration) -> ParsedFile {
        let tree = Parser.parse(source: text)
        let visitor = Collector(file: path, tree: tree, branchBudget: configuration.maxBranchPoints)
        visitor.walk(tree)
        if tree.hasError {
            visitor.evidence.append(Evidence(id: "swift.parse", line: 1, detail: "SwiftSyntax recovered from a syntax error."))
        }
        for fix in edits(in: tree, text: text, visitor: visitor) {
            visitor.evidence.append(Evidence(id: fix.ruleID, line: fix.line, detail: "Source-local rewrite available."))
        }
        let imports = Set(visitor.imports)
        let findings = visitor.evidence.filter {
            let rule = $0.id
            if rule.hasPrefix("a11y.") || rule.hasPrefix("design.") || rule.hasPrefix("migration.") && rule != "migration.empty-array-check"
                || ["performance.body-work", "platform.api", "performance.unstable-identity", "architecture.network-in-view",
                    "localization.verbatim-text"].contains(rule) {
                return imports.contains("SwiftUI")
            }
            if rule == "privacy.public-log" { return imports.contains("OSLog") || imports.contains("os") }
            return true
        }
        return ParsedFile(
            source: SourceFile(path: path, imports: imports.sorted(), symbols: visitor.symbols,
                               lines: text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count),
            evidence: findings,
            bodies: visitor.bodies
        )
    }

    static func safeEdits(_ text: String) -> [SourceEdit] {
        let tree = Parser.parse(source: text)
        let visitor = Collector(file: "", tree: tree, branchBudget: .max)
        visitor.walk(tree)
        return edits(in: tree, text: text, visitor: visitor)
    }

    private static func edits(in tree: SourceFileSyntax, text: String, visitor: Collector) -> [SourceEdit] {
        guard !tree.hasError else { return [] }
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let declarations: [SourceEdit] = tree.statements.compactMap { item in
            guard item.item.is(DeclSyntax.self), let token = item.semicolon,
                  token.presence == .present else { return nil }
            let offset = token.positionAfterSkippingLeadingTrivia
            let location = visitor.locations.location(for: offset)
            guard lines.indices.contains(location.line - 1) else { return nil }
            let content = lines[location.line - 1]
            let utf8 = content.utf8
            guard let start = utf8.index(utf8.startIndex, offsetBy: location.column, limitedBy: utf8.endIndex) else { return nil }
            let suffix = String(decoding: utf8[start...], as: UTF8.self).trimmingCharacters(in: .whitespaces)
            guard suffix.isEmpty || suffix.hasPrefix("//") else { return nil }
            let following = item.nextToken(viewMode: .sourceAccurate)
            guard following == nil || following?.tokenKind == .endOfFile ||
                following.map({ visitor.line($0) > location.line }) == true else { return nil }
            let ruleID = item.item.is(ImportDeclSyntax.self) ? "style.import-semicolon" : "style.statement-semicolon"
            return SourceEdit(ruleID: ruleID, line: location.line, start: offset.utf8Offset,
                              end: offset.utf8Offset + 1, replacement: "")
        }
        return declarations + visitor.arrayEdits
    }
}
