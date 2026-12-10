import Gherkin
import Testing

/// One scenario of a feature file, as an argument of the parameterized test that runs them all.
struct FeatureScenario: Sendable, Identifiable, CustomTestStringConvertible {
    let pickle: Pickle
    /// Its file's absolute path.
    let filePath: String

    var id: String {
        pickle.id
    }

    var fileName: String {
        String(filePath.split(separator: "/").last ?? Substring(filePath))
    }

    /// Its file, line and name, such as `relational_boundary.feature:30 < becomes <=`. An outline's line is its example
    /// row's, and an outline whose name has no placeholder gets the row's values after it, so that each row's test
    /// case has a name of its own.
    var testDescription: String {
        var description = "\(fileName):\(pickle.exampleLine ?? pickle.line) \(pickle.name)"
        let values = pickle.exampleValues.map(\.value)
        if !values.isEmpty, !values.contains(where: { pickle.name.contains($0) }) {
            description += " (" + values.joined(separator: ", ") + ")"
        }
        if pickle.tags.contains("@undecided") {
            description += " [@undecided]"
        }
        return description
    }

    /// Whether it is tagged `@wip`, expected not to pass yet.
    var isWorkInProgress: Bool {
        pickle.tags.contains("@wip")
    }

    /// `line` of its feature file, where Xcode shows an issue recorded there.
    func sourceLocation(line: Int) -> SourceLocation {
        SourceLocation(fileID: "muterSpecs/\(fileName)", filePath: filePath, line: line, column: 1)
    }
}
