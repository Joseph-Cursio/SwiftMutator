import SwiftParser
import SwiftSyntax

/// Collects what a package manifest declares: its targets, each a call such as `.target(name: "Kit", path: "Code")`,
/// its products, as `.library(name: "Kit", targets: ["Kit"])`, the paths of the local packages it depends on, and
/// whether it depends on a remote one. A target named as a dependency, `.target(name: "Kit")`, is one the manifest
/// declares too.
final class ManifestVisitor: SyntaxVisitor {
    /// What the manifest whose text is `text` declares.
    static func reading(_ text: String) -> ManifestVisitor {
        let visitor = ManifestVisitor(viewMode: .sourceAccurate)
        visitor.walk(Parser.parse(source: text))
        return visitor
    }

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
    /// Whether a target's name or path isn't a literal, or may be set after the target is made.
    private(set) var computesATarget = false
    /// The names of its products, and of its executable targets, which are products without being declared.
    private(set) var products: Set<String> = []
    /// Whether a product's name isn't a literal.
    private(set) var computesAProduct = false
    /// The paths of the local packages it depends on, each by `.package(path: "…")` or with a `name:` too, as written.
    private(set) var packagePaths: [String] = []
    /// Whether it gives a local package's path by anything but a literal, as `"../\(name)"` or `root + "/Core"`.
    private(set) var computesAPackagePath = false
    private(set) var dependsOnARemotePackage = false

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let called = Self.name(of: node.calledExpression) {
            addTarget(calling: called, with: node.arguments)
            addProduct(calling: called, with: node.arguments)
            if called == "package" {
                addPackage(with: node.arguments)
            }
        }
        return .visitChildren
    }

    /// The name of what `called` calls, without its backticks: of a member, as `.target` or `Target.target`, or a bare
    /// `target`, as an extension of `Target` can call it.
    private static func name(of called: ExprSyntax) -> String? {
        let named = called.as(MemberAccessExprSyntax.self)?.declName ?? called.as(DeclReferenceExprSyntax.self)
        return named?.baseName.identifier?.name
    }

    /// `path = folder`, `path += "/Kit"` or `path?.append("/Kit")` in an extension of `Target`, with the operators not
    /// yet folded.
    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        let elements = Array(node.elements)
        for (assigned, sign) in zip(elements, elements.dropFirst())
            where sign.is(AssignmentExprSyntax.self) || sign.is(BinaryOperatorExprSyntax.self) {
            computesATarget = computesATarget || Self.isABarePath(assigned)
        }
        return .visitChildren
    }

    /// Whether `expression` is `path`, `path!` or `path?`, of nothing.
    private static func isABarePath(_ expression: ExprSyntax) -> Bool {
        let unwrapped = expression.as(ForceUnwrapExprSyntax.self)?.expression
            ?? expression.as(OptionalChainingExprSyntax.self)?.expression
            ?? expression
        return unwrapped.as(DeclReferenceExprSyntax.self)?.baseName.text == "path"
    }

    /// `target.path = "Code/\(target.name)"`, or `package.targets[0].path! += "/Kit"`: any use of something's path is
    /// taken to change a target's. An argument label isn't one.
    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if node.base != nil, node.declName.baseName.text == "path" || node.base.map(Self.isABarePath) ?? false {
            computesATarget = true
        }
        addPackage(madeBy: node)
        return .visitChildren
    }

    /// `.map(Package.Dependency.package(path:))`, which names the function rather than call it, so that what it is
    /// given can't be read.
    private func addPackage(madeBy function: MemberAccessExprSyntax) {
        let isCalled = function.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id == function.id
        guard !isCalled, Self.name(of: ExprSyntax(function)) == "package" else { return }
        let labels = function.declName.argumentNames?.arguments.map(\.name.text)
        computesAPackagePath = computesAPackagePath || labels?.contains("path") ?? true
        dependsOnARemotePackage = dependsOnARemotePackage || labels.map { !$0.contains("path") } ?? true
    }

    private func addPackage(with arguments: LabeledExprListSyntax) {
        if let path = arguments.literal("path") {
            packagePaths.append(path)
        } else if arguments.expression("path") != nil {
            computesAPackagePath = true
        } else if ["url", "id"].contains(where: { arguments.expression($0) != nil }) {
            // `.package(url:…)`, or `.package(id:…)` from a registry.
            dependsOnARemotePackage = true
        }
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
