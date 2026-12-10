import Foundation

/// A parameter of a `CucumberExpression`.
public enum ParameterType: String, Sendable, Hashable, CaseIterable {
    /// A whole number, which may be negative.
    case int
    /// A number with an optional fraction.
    case float
    /// Anything up to the next whitespace.
    case word
    /// Text in double or single quotes, which the value leaves out.
    case string

    /// The pattern it matches, with one capture group for each of `groupCount`.
    var pattern: String {
        switch self {
        case .int: #"(-?\d+)"#
        case .float: #"(-?\d*\.?\d+)"#
        case .word: #"(\S+)"#
        case .string: #"(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')"#
        }
    }

    var groupCount: Int {
        self == .string ? 2 : 1
    }

    func value(of capture: String) -> ParameterValue? {
        switch self {
        case .int: Int(capture).map(ParameterValue.int)
        case .float: Double(capture).map(ParameterValue.float)
        case .word: .word(capture)

        case .string:
            .string(capture.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\'", with: "'"))
        }
    }
}

/// A parameter's value, typed as its parameter says.
public enum ParameterValue: Sendable, Hashable {
    /// An `{int}`.
    case int(Int)
    /// A `{float}`.
    case float(Double)
    /// A `{word}`.
    case word(String)
    /// A `{string}`, without its quotes.
    case string(String)

    /// The value as text: a word or string as it is, a number as Swift writes it.
    public var text: String {
        switch self {
        case let .int(value): String(value)
        case let .float(value): String(value)
        case let .word(value), let .string(value): value
        }
    }
}

/// Why a step definition's phrase can't be read.
public struct ExpressionError: Error, Sendable, Hashable, CustomStringConvertible {
    /// The phrase.
    public var expression: String
    /// What is wrong with it.
    public var message: String

    /// The phrase and what is wrong with it.
    public var description: String {
        "\"\(expression)\" can't be read: \(message)."
    }

    /// `message` about `expression`.
    public init(expression: String, message: String) {
        self.expression = expression
        self.message = message
    }
}

/// A step definition's phrase: literal text with `{int}`, `{float}`, `{word}` and `{string}` parameters, the subset of
/// Cucumber Expressions the specs need. `\{` stands for a brace. It matches a step's whole text or nothing.
public struct CucumberExpression: Sendable, Hashable, CustomStringConvertible {
    /// The phrase as written.
    public let source: String
    /// The regular expression it stands for, without anchors.
    let pattern: String
    /// Its parameters, in order.
    let parameterTypes: [ParameterType]

    /// The phrase as written.
    public var description: String {
        source
    }

    /// The expression `source` writes. Throws an `ExpressionError` for an unknown parameter or a stray brace.
    public init(_ source: String) throws {
        self.source = source
        var regex = ""
        var types: [ParameterType] = []
        var literal = ""
        var characters = source.makeIterator()
        while let character = characters.next() {
            switch character {
            case "\\":
                literal.append(characters.next() ?? "\\")

            case "{":
                regex += NSRegularExpression.escapedPattern(for: literal)
                literal = ""
                let type = try Self.parameter(after: &characters, in: source)
                regex += type.pattern
                types.append(type)

            case "}":
                throw ExpressionError(expression: source, message: "a } with no { before it")

            default:
                literal.append(character)
            }
        }
        pattern = regex + NSRegularExpression.escapedPattern(for: literal)
        parameterTypes = types
    }

    /// The values of the parameters if the whole of `text` matches, in order, or nil if it doesn't.
    public func match(_ text: String) -> [ParameterValue]? {
        // Escaped literals and fixed parameter patterns always compile.
        guard let regex = try? NSRegularExpression(pattern: "\\A\(pattern)\\z"),
              let result = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else {
            return nil
        }
        var group = 1
        var values: [ParameterValue] = []
        for type in parameterTypes {
            let captures = (group..<(group + type.groupCount)).compactMap { index in
                Range(result.range(at: index), in: text).map { String(text[$0]) }
            }
            group += type.groupCount
            guard let capture = captures.first, let value = type.value(of: capture) else {
                return nil
            }
            values.append(value)
        }
        return values
    }

    private static func parameter(
        after characters: inout String.Iterator,
        in source: String
    ) throws -> ParameterType {
        var name = ""
        while let character = characters.next() {
            guard character != "}" else {
                guard let type = ParameterType(rawValue: name) else {
                    let known = ParameterType.allCases.map { "{\($0.rawValue)}" }.joined(separator: ", ")
                    throw ExpressionError(expression: source, message: "{\(name)} isn't one of \(known)")
                }
                return type
            }
            name.append(character)
        }
        throw ExpressionError(expression: source, message: "a { with no } after it")
    }
}
