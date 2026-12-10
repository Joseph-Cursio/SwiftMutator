import Foundation
import Gherkin

/// A `.feature` file that couldn't be read or parsed, and where.
struct FeatureFileError: Sendable, CustomStringConvertible {
    /// The file's absolute path.
    let filePath: String
    let line: Int
    let message: String

    var description: String {
        "\(filePath):\(line): \(message)"
    }
}

/// A `.feature` file, parsed.
struct ParsedFeatureFile: Sendable {
    /// The file's absolute path.
    let filePath: String
    let document: GherkinDocument
}

/// Every `.feature` file under Specs/Features, parsed and compiled once, for every test to read.
struct FeatureFiles: Sendable {
    /// Specs/Features, found from this file's path, so it is the checkout's wherever the package is built.
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Features")

    static let shared = Self(directory: directory)

    let parsed: [ParsedFeatureFile]
    /// The files that couldn't be read or parsed, which the tests fail on rather than leave out.
    let errors: [FeatureFileError]
    /// Every scenario of the parsed files, an outline's once for each example row.
    let scenarios: [FeatureScenario]

    init(directory: URL) {
        var files: [ParsedFeatureFile] = []
        var failures: [FeatureFileError] = []
        for url in Self.featureFiles(in: directory, errors: &failures) {
            do {
                let source = try String(contentsOf: url, encoding: .utf8)
                let prefix = directory.path + "/"
                let uri = url.path.hasPrefix(prefix) ? String(url.path.dropFirst(prefix.count)) : url.lastPathComponent
                files.append(ParsedFeatureFile(
                    filePath: url.path,
                    document: try GherkinParser.parse(source, uri: uri)
                ))
            } catch let error as GherkinError {
                failures.append(FeatureFileError(filePath: url.path, line: error.line, message: error.message))
            } catch {
                failures.append(FeatureFileError(filePath: url.path, line: 1, message: "Can't be read: \(error)"))
            }
        }
        parsed = files
        errors = failures
        scenarios = files.flatMap { file in
            PickleCompiler.compile(file.document).map { FeatureScenario(pickle: $0, filePath: file.filePath) }
        }
    }

    /// The `.feature` files anywhere under `directory`, sorted by path so the scenarios keep one order.
    private static func featureFiles(in directory: URL, errors: inout [FeatureFileError]) -> [URL] {
        guard let walk = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else {
            errors.append(FeatureFileError(filePath: directory.path, line: 1, message: "The folder can't be read."))
            return []
        }
        return walk
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "feature" }
            .sorted { $0.path < $1.path }
    }
}
