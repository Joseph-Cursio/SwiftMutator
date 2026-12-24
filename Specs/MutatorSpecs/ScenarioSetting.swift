import Foundation
import Gherkin
@testable import muterCore

/// A number a run is given for one of its checks, by a flag or by the key in `muter.conf.yml` the flag replaces.
enum ScenarioSetting {
    case failUnder, maxScoreDrop, maxDoubtfulKills

    var flag: String {
        switch self {
        case .failUnder: "--fail-under"
        case .maxScoreDrop: "--max-score-drop"
        case .maxDoubtfulKills: "--max-doubtful-kills"
        }
    }

    var key: String {
        switch self {
        case .failUnder: "failUnder"
        case .maxScoreDrop: "maxScoreDrop"
        case .maxDoubtfulKills: "maxDoubtfulKills"
        }
    }

    /// The flag's value, as the command line's parser reads it, or the error it stops with.
    func flagValue(_ text: String) throws -> Double? {
        let arguments = try ReportArguments.parse([flag, text])
        return switch self {
        case .failUnder: arguments.failUnder
        case .maxScoreDrop: arguments.maxScoreDrop
        case .maxDoubtfulKills: arguments.maxDoubtfulKills.map(Double.init)
        }
    }

    /// The key's value in a configuration file that gives `text` for it, or the error the file is refused with.
    func keyValue(_ text: String) throws -> Double? {
        let configuration = try configuration(text)
        return switch self {
        case .failUnder: configuration.failUnder
        case .maxScoreDrop: configuration.gates.maxScoreDrop
        case .maxDoubtfulKills: configuration.gates.maxDoubtfulKills.map(Double.init)
        }
    }

    /// The configuration of a file whose key is `text`, or that has none.
    func configuration(_ text: String?) throws -> MuterConfiguration {
        let lines = ["executable: /usr/bin/swift", "arguments: [test]"] + (text.map { ["\(key): \($0)"] } ?? [])
        return try MuterConfiguration(from: Data(lines.joined(separator: "\n").utf8))
    }

    /// `Then … both take it`: each reads `text` as that number.
    func checkBothTake(_ text: String) throws {
        let taken = [try flagValue(text), try keyValue(text)]
        try expect(taken == [Double(text), Double(text)], "\(text) was read as \(taken).")
    }

    /// `Then … both refuse it`: the flag with a usage error, and the key with an error that names it.
    func checkBothRefuse(_ text: String) throws {
        let usage = try Self.error("\(flag) takes \(text)") { try flagValue(text) }
        let status = MuterCommand.exitCode(for: usage).rawValue
        try expect(status == 64, "\(flag) refuses \(text) with status \(status), not 64, a usage error's.")
        let error = try Self.error("\(key) takes \(text)") { try keyValue(text) }
        let namesTheKey = "\(error)".contains("\(key) must be")
            || (self == .maxDoubtfulKills && isAnotherKind(error))
        try expect(namesTheKey, "\(text) is refused for something else: \(error)")
    }

    /// Whether `error` is the decoder's own, that the key holds a value of another kind, as a word for a whole number.
    private func isAnotherKind(_ error: any Error) -> Bool {
        guard case let DecodingError.typeMismatch(_, context) = error else { return false }
        return context.codingPath.map(\.stringValue) == [key]
    }

    /// The error `read` stops with, or a failure that starts with `taken` if it stops with none.
    static func error<Value>(_ taken: String, from read: () throws -> Value) throws -> any Error {
        let value: Value
        do {
            value = try read()
        } catch {
            return error
        }
        throw StepFailure("\(taken), as \(String(describing: value)).")
    }
}
