import Gherkin
import GherkinTesting
@testable import muterCore
import Testing

/// Every operator has a feature that says what it does, tagged `@operator:` and its name.
struct OperatorCoverageTests {
    /// The operators no feature documents yet. A new feature takes its operator off, and the test fails until it does,
    /// so the list can't go stale.
    static let operatorsWithoutAFeature: Set<MutationOperator.Id> = [
        .removeSideEffects,
        .logicalOperator,
        .swapTernary,
        .negateConditional,
        .arithmeticOperator,
        .flipBooleanLiteral,
        .replaceBooleanValue,
        .replaceReturnValue,
        .replaceNilCoalescing,
    ]

    static let tagPrefix = "@operator:"

    /// The operator names the features' `@operator:` tags give.
    static var documented: [String] {
        FeatureFiles.shared.parsed
            .flatMap { $0.document.feature?.tags ?? [] }
            .compactMap { tag in tag.name.hasPrefix(tagPrefix) ? String(tag.name.dropFirst(tagPrefix.count)) : nil }
    }

    @Test(arguments: MutationOperator.Id.allCases)
    func everyOperatorHasAFeature(_ operatorId: MutationOperator.Id) {
        let name = operatorId.rawValue
        if Self.documented.contains(name) {
            #expect(
                !Self.operatorsWithoutAFeature.contains(operatorId),
                "A feature is tagged @operator:\(name), so take \(name) off operatorsWithoutAFeature."
            )
        } else {
            #expect(
                Self.operatorsWithoutAFeature.contains(operatorId),
                "No feature is tagged @operator:\(name). Write one, or put \(name) in operatorsWithoutAFeature."
            )
        }
    }

    @Test
    func everyOperatorTagNamesAnOperator() {
        for name in Self.documented {
            #expect(
                MutationOperator.Id(rawValue: name) != nil,
                "@operator:\(name) names no operator. The operators are \(MutationOperator.Id.description)."
            )
        }
    }

    /// Only a feature's tag counts, so one on a rule, scenario or examples would document nothing, unnoticed.
    @Test
    func everyOperatorTagIsOnAFeature() {
        for file in FeatureFiles.shared.parsed {
            let fileName = file.filePath.split(separator: "/").last ?? ""
            for tag in Self.misplacedOperatorTags(in: file.document) {
                let message = "\(tag.name) is on a rule, scenario or examples, where it counts for nothing. Put it on "
                    + "the Feature."
                Issue.record(
                    "\(message)",
                    sourceLocation: SourceLocation(
                        fileID: "muterSpecs/\(fileName)", filePath: file.filePath, line: tag.line, column: 1
                    )
                )
            }
        }
    }

    /// The `@operator:` tags in `document` that aren't on its feature.
    static func misplacedOperatorTags(in document: GherkinDocument) -> [Gherkin.Tag] {
        let tags = document.feature?.children.flatMap { child -> [Gherkin.Tag] in
            switch child {
            case .background: []
            case let .scenario(scenario): Self.tags(of: scenario)
            case let .rule(rule): rule.tags + rule.children.flatMap(Self.tags(of:))
            }
        }
        return (tags ?? []).filter { $0.name.hasPrefix(tagPrefix) }
    }

    private static func tags(of child: RuleChild) -> [Gherkin.Tag] {
        switch child {
        case .background: []
        case let .scenario(scenario): tags(of: scenario)
        }
    }

    private static func tags(of scenario: Scenario) -> [Gherkin.Tag] {
        scenario.tags + scenario.examples.flatMap(\.tags)
    }
}
