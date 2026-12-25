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
    var bodies: [(line: Int, tokens: String)] = []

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
            bodies.append((line(node), tokens.joined(separator: "\u{1F}")))
        }
        return .visitChildren
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for binding in node.bindings where binding.pattern.trimmedDescription == "body" {
            let tokens = Set(binding.accessorBlock?.tokens(viewMode: .sourceAccurate).map(\.text) ?? [])
            let candidates = tokens.intersection(["contentsOf", "sorted", "FileManager"])
            if !candidates.isEmpty {
                add("performance.body-work", binding, candidates.sorted().joined(separator: ", "))
            }
        }
        return .visitChildren
    }

    override func visit(_ node: AttributeSyntax) -> SyntaxVisitorContinueKind {
        if node.attributeName.trimmedDescription == "Observable" {
            add("platform.observation", node, "@Observable")
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        switch node.calledExpression.trimmedDescription {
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

    func add(_ id: String, _ node: some SyntaxProtocol, _ detail: String) {
        evidence.append(Evidence(id: id, line: line(node), detail: detail))
    }

    private func symbol(_ name: String, _ kind: String, _ node: some SyntaxProtocol) {
        symbols.append(Symbol(name: name, kind: kind, line: line(node), branchPoints: nil))
    }
}

private extension Syntax {
    var ancestorsContainConditional: Bool {
        var current = parent
        while let node = current {
            if node.is(IfConfigDeclSyntax.self) { return true }
            current = node.parent
        }
        return false
    }
}

struct ImportFix {
    let line: Int
    let offset: Int
}

enum SwiftAnalysis {
    static func parse(_ text: String, path: String, configuration: Configuration) -> ParsedFile {
        let tree = Parser.parse(source: text)
        let visitor = Collector(file: path, tree: tree, branchBudget: configuration.maxBranchPoints)
        visitor.walk(tree)
        if tree.hasError {
            visitor.evidence.append(Evidence(id: "swift.parse", line: 1, detail: "SwiftSyntax recovered from a syntax error."))
        }
        for fix in importFixes(text, tree: tree) {
            visitor.evidence.append(Evidence(id: "style.import-semicolon", line: fix.line, detail: "Standalone import."))
        }
        let imports = Set(visitor.imports)
        let findings = visitor.evidence.filter {
            switch $0.id {
            case "a11y.image-button", "performance.body-work", "migration.navigation-view":
                imports.contains("SwiftUI")
            default:
                true
            }
        }
        return ParsedFile(
            source: SourceFile(path: path, imports: imports.sorted(), symbols: visitor.symbols,
                               lines: text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count),
            evidence: findings,
            bodies: visitor.bodies
        )
    }

    static func importFixes(_ text: String, tree: SourceFileSyntax? = nil) -> [ImportFix] {
        let tree = tree ?? Parser.parse(source: text)
        guard !tree.hasError else { return [] }
        let locations = SourceLocationConverter(fileName: "", tree: tree)
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return tree.statements.compactMap { item in
            guard item.item.is(ImportDeclSyntax.self), let token = item.semicolon,
                  token.presence == .present else { return nil }
            let offset = token.positionAfterSkippingLeadingTrivia
            let line = locations.location(for: offset).line
            guard lines.indices.contains(line - 1),
                  lines[line - 1].trimmingCharacters(in: .whitespaces)
                    .range(of: #"^(?:@\w+\s+)*import\s+[^;]+;\s*(?://.*)?$"#, options: .regularExpression) != nil
            else { return nil }
            return ImportFix(line: line, offset: offset.utf8Offset)
        }
    }
}
