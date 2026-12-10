/// Why a `.feature` file couldn't be parsed, and where.
public struct GherkinError: Error, Sendable, Hashable, CustomStringConvertible {
    /// The file, as it was given to the parser.
    public var uri: String
    /// The 1-based line the problem is on.
    public var line: Int
    /// What is wrong, in a sentence.
    public var message: String

    /// `uri:line: message`, as a compiler names a place, so a terminal or editor can jump to it.
    public var description: String {
        "\(uri):\(line): \(message)"
    }

    /// The problem `message` on `line` of `uri`.
    public init(uri: String, line: Int, message: String) {
        self.uri = uri
        self.line = line
        self.message = message
    }
}
