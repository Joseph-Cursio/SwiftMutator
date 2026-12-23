import SwiftSyntax

/// Collects what a package manifest declares: its targets, each a call such as `.target(name: "Kit", path: "Code")`,
/// its products, as `.library(name: "Kit", targets: ["Kit"])`, and whether it depends on a remote package. A target
/// named as a dependency, `.target(name: "Kit")`, is one the manifest declares too.
final class ManifestVisitor: SyntaxVisitor {
    struct Target {
        let kind: TargetKind
        let name: String
        let path: String?
    }

    enum TargetKind {
        case test
        case plugin
        case other
    }

    private static let targetKinds: [String: TargetKind] = [
        "target": .other, "executableTarget": .other, "macro": .other, "systemLibrary": .other,
        "testTarget": .test, "plugin": .plugin,
    ]

    private(set) var targets: [Target] = []
    /// Whether a target's name or path isn't a literal, or is set after the target is made.
    private(set) var computesATarget = false
    /// The names of its products, and of its executable targets, which are products without being declared.
    private(set) var products: Set<String> = []
    /// Whether a product's name isn't a literal.
    private(set) var computesAProduct = false
    private(set) var dependsOnARemotePackage = false

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let called = node.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text {
            addTarget(calling: called, with: node.arguments)
            addProduct(calling: called, with: node.arguments)
            // `.package(url:…)`, or `.package(id:…)` from a registry.
            if called == "package", ["url", "id"].contains(where: { node.arguments.expression($0) != nil }) {
                dependsOnARemotePackage = true
            }
        }
        return .visitChildren
    }

    /// `target.path = "Code/\(target.name)"`, with its operators not yet folded.
    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        let elements = Array(node.elements)
        for (assigned, sign) in zip(elements, elements.dropFirst()) where sign.is(AssignmentExprSyntax.self) {
            if assigned.as(MemberAccessExprSyntax.self)?.declName.baseName.text == "path" {
                computesATarget = true
            }
        }
        return .visitChildren
    }

    private func addTarget(calling called: String, with arguments: LabeledExprListSyntax) {
        // `.plugin(name: "Lint", package: "Linter")` uses another package's, and `.plugin(name:targets:)` is a product.
        guard let kind = Self.targetKinds[called],
              arguments.expression("package") == nil, arguments.expression("targets") == nil
        else {
            return
        }
        let path = arguments.expression("path")
        guard let name = arguments.literal("name"), path == nil || arguments.literal("path") != nil else {
            computesATarget = true
            return
        }
        targets.append(Target(kind: kind, name: name, path: arguments.literal("path")))
    }

    private func addProduct(calling called: String, with arguments: LabeledExprListSyntax) {
        // `.plugin(name:capability:)` is a target, and `.executable(…)`, `.library(…)` and `.plugin(…)` with targets
        // are products.
        let isAProduct = ["library", "executable", "plugin"].contains(called) && arguments.expression("targets") != nil
        guard isAProduct || called == "executableTarget" else { return }
        if let name = arguments.literal("name") {
            products.insert(name)
        } else {
            computesAProduct = true
        }
    }
}

private extension LabeledExprListSyntax {
    func expression(_ label: String) -> ExprSyntax? {
        first { $0.label?.text == label }?.expression
    }

    /// The value of the argument `label`, when it is a string literal without interpolation.
    func literal(_ label: String) -> String? {
        expression(label)?.as(StringLiteralExprSyntax.self)?.representedLiteralValue
    }
}
