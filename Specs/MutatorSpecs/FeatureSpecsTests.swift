import Gherkin
import GherkinTesting
import Testing

/// Where the features are found, and which tags the coverage test reads. How a scenario's run is reported is
/// SwiftGherkin's, and tested there.
struct FeatureSpecsTests {
    @Test
    func theFeaturesAreFoundUnderSpecsFeaturesAndShownUnderMuterSpecs() throws {
        let files = FeatureFiles.shared
        #expect(files.directory.path.hasSuffix("/Specs/Features"))
        #expect(files.module == "muterSpecs")
        let scenario = try #require(files.scenarios.first)
        #expect(scenario.sourceLocation(line: 1).fileID == "muterSpecs/\(scenario.fileName)")
    }

    @Test
    func anOperatorTagCountsOnlyOnTheFeature() throws {
        let document = try GherkinParser.parse(
            """
            @operator:OnTheFeature
            Feature: F
              @operator:OnARule
              Rule: R
                @operator:OnAScenario @other
                Scenario Outline: S
                  Given <a>

                  @operator:OnExamples
                  Examples:
                    | a |
                    | 1 |
            """,
            uri: "t.feature"
        )
        let misplaced = OperatorCoverageTests.misplacedOperatorTags(in: document)
        #expect(misplaced.map(\.name) == ["@operator:OnARule", "@operator:OnAScenario", "@operator:OnExamples"])
        #expect(misplaced.map(\.line) == [3, 5, 9])
    }
}
