import Foundation

/// The parser's state as it reads a file line by line. A feature, rule, background, scenario and examples are each
/// held open while their lines come, and folded into the one above them once something else starts.
struct DocumentBuilder {
    /// What a line is, judged by its first characters.
    enum LineKind {
        case blank
        case comment(String)
        case tags(String)
        case tableRow(String)
        case docString
        case header(HeaderKind, keyword: String, name: String)
        case step(keyword: String, type: StepKeyword, text: String)
        case other(String)
    }

    /// The keywords that end in a colon.
    enum HeaderKind {
        case feature, rule, background, scenario, outline, examples
    }

    /// A keyword line: which keyword, as written, and the name after its colon.
    struct Header {
        let kind: HeaderKind
        let keyword: String
        let name: String
    }

    /// The element whose free text is being read, until its first step, table or keyword.
    enum DescriptionOwner {
        case feature, rule, background, scenario, examples
    }

    let uri: String
    let lines: [String]
    /// The 0-based index of the line being read.
    var index = 0
    var comments: [Comment] = []
    /// The tags read since the last element, for the next feature, rule, scenario or examples.
    var pendingTags: [Tag] = []
    var feature: Feature?
    var rule: Rule?
    var background: Background?
    var scenario: Scenario?
    var examples: Examples?
    var descriptionOwner: DescriptionOwner?
    var descriptionLines: [String] = []
    /// The 1-based line of each of `descriptionLines`.
    var descriptionLineNumbers: [Int] = []

    /// The 1-based number of the line being read.
    var lineNumber: Int {
        index + 1
    }

    init(uri: String, source: String) {
        self.uri = uri
        // A byte order mark isn't text, and whether reading the file drops it depends on the platform.
        var scalars = Substring(source).unicodeScalars
        if scalars.first == "\u{FEFF}" {
            scalars.removeFirst()
        }
        // Lines end at `\n` alone, with any `\r` before it dropped, as the reference parser reads them: splitting at
        // every Unicode newline would split a doc string at a form feed and shift every line number after it.
        lines = scalars.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            String(Substring(line.last == "\r" ? line.dropLast() : line))
        }
    }

    mutating func build() throws -> GherkinDocument {
        while index < lines.count {
            try read(classify(lines[index]))
            index += 1
        }
        closeDescription()
        try closeRule()
        if let tag = pendingTags.first {
            throw failure(
                "Tags must be followed by a Feature, Rule, Scenario or Examples, but the file ends.",
                tag.line
            )
        }
        return GherkinDocument(uri: uri, feature: feature, comments: comments)
    }

    func failure(_ message: String, _ line: Int? = nil) -> GherkinError {
        GherkinError(uri: uri, line: line ?? lineNumber, message: message)
    }

    private func classify(_ line: String) -> LineKind {
        let text = line.trimmingCharacters(in: .whitespaces)
        if text.isEmpty {
            return .blank
        }
        if let kind = classifyByFirstCharacter(text) {
            return kind
        }
        if let header = header(in: text) {
            return .header(header.kind, keyword: header.keyword, name: header.name)
        }
        if let step = Keywords.steps.first(where: { text.hasPrefix($0.keyword) }) {
            let stepText = String(text.dropFirst(step.keyword.count)).trimmingCharacters(in: .whitespaces)
            return .step(keyword: step.keyword, type: step.type, text: stepText)
        }
        return .other(text)
    }

    private func classifyByFirstCharacter(_ text: String) -> LineKind? {
        if text.hasPrefix("#") {
            return .comment(text)
        }
        if text.hasPrefix("@") {
            return .tags(text)
        }
        if text.hasPrefix("|") {
            return .tableRow(text)
        }
        if text.hasPrefix("\"\"\"") || text.hasPrefix("```") {
            return .docString
        }
        return nil
    }

    private func header(in text: String) -> Header? {
        let kinds: [(HeaderKind, [String])] = [
            (.feature, Keywords.feature), (.rule, Keywords.rule), (.background, Keywords.background),
            (.outline, Keywords.outline), (.scenario, Keywords.scenario), (.examples, Keywords.examples),
        ]
        for (kind, keywords) in kinds {
            for keyword in keywords where text.hasPrefix(keyword + ":") {
                let name = text.dropFirst(keyword.count + 1).trimmingCharacters(in: .whitespaces)
                return Header(kind: kind, keyword: keyword, name: name)
            }
        }
        return nil
    }

    private mutating func read(_ kind: LineKind) throws {
        try checkPendingTags(before: kind)
        switch kind {
        case .blank:
            if descriptionOwner != nil {
                descriptionLines.append("")
                descriptionLineNumbers.append(lineNumber)
            }

        case let .comment(text):
            try readComment(text)

        case let .tags(text):
            try readTags(text)

        case let .tableRow(text):
            try readTableRow(text)

        case .docString:
            try readDocString()

        case let .header(kind, keyword, name):
            try readHeader(kind, keyword: keyword, name: name)

        case let .step(keyword, type, text):
            try readStep(keyword: keyword, type: type, text: text)

        case let .other(text):
            try readOther(text)
        }
    }

    /// Tags belong to the next feature, rule, scenario or examples, so anything else after them is an error.
    private func checkPendingTags(before kind: LineKind) throws {
        guard let tag = pendingTags.first else {
            return
        }
        switch kind {
        case .blank, .comment, .tags, .header(.feature, _, _), .header(.rule, _, _), .header(.scenario, _, _),
             .header(.outline, _, _), .header(.examples, _, _):
            return

        default:
            throw failure(
                "Expected a Feature, Rule, Scenario or Examples after the tags on line \(tag.line). "
                    + "A Background, step, table or text can't be tagged."
            )
        }
    }

    private mutating func readComment(_ text: String) throws {
        comments.append(Comment(line: lineNumber, text: text))
        // Only `# language: xx`, with one word after the colon, says the file's language. Any other comment, such as
        // `# language notes: ...`, is just a comment.
        guard feature == nil, let colon = text.firstIndex(of: ":"),
              text[text.index(after: text.startIndex)..<colon].trimmingCharacters(in: .whitespaces) == "language"
        else {
            return
        }
        let language = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        guard !language.isEmpty, !language.contains(where: \.isWhitespace) else {
            return
        }
        if language != "en" {
            throw failure("Only English keywords are read, but the file says it is in \"\(language)\".")
        }
    }

    private mutating func readTags(_ text: String) throws {
        closeDescription()
        // A comment may follow the tags, after a space or a tab.
        let words = text.split(whereSeparator: \.isWhitespace).prefix { !$0.hasPrefix("#") }
        for word in words {
            guard word.hasPrefix("@"), word.count > 1 else {
                throw failure("\"\(word)\" isn't a tag: a tag starts with @, and a tag line holds only tags.")
            }
            pendingTags.append(Tag(line: lineNumber, name: String(word)))
        }
    }

    private mutating func readOther(_ text: String) throws {
        if let owner = descriptionOwner {
            try checkDescription(text, of: owner)
            descriptionLines.append(text)
            descriptionLineNumbers.append(lineNumber)
            return
        }
        try requireFeature()
        throw failure(
            "Unknown line \"\(text)\". Expected a step (Given, When, Then, And, But or *), a table row, a doc string, "
                + "a tag, a comment, or a keyword such as Scenario:."
        )
    }

    /// A scenario, background or examples rarely needs a description, so a line of one that looks like a step or a
    /// keyword is a mistake: read as description, a step would be left out, and the scenario could pass having checked
    /// nothing. A feature's or rule's description is prose, and may say anything.
    private func checkDescription(_ text: String, of owner: DescriptionOwner) throws {
        let element: String
        switch owner {
        case .feature, .rule: return
        case .background: element = "background's"
        case .scenario: element = "scenario's"
        case .examples: element = "examples'"
        }
        if Self.looksLikeStep(text) {
            throw failure(
                "\"\(text)\" would be read as the \(element) description, but it looks like a step. A step starts "
                    + "with Given, When, Then, And, But or *, capitalised as here and followed by a space."
            )
        }
        if let keyword = Self.headerKeyword(mistypedIn: text) {
            throw failure(
                "\"\(text)\" would be read as the \(element) description, but it looks like \(keyword):, which "
                    + "must be capitalised as here and followed by a colon."
            )
        }
    }

    /// Whether `text` starts with a step's keyword in any case, or with a `*` that has no space after it.
    static func looksLikeStep(_ text: String) -> Bool {
        let firstWord = text.prefix { !$0.isWhitespace }.lowercased()
        return text.hasPrefix("*") || Keywords.steps.contains { $0.keyword.lowercased().trimmed == firstWord }
    }

    /// The header keyword `text` starts with, in any case and without the colon that would make it one, or nil.
    static func headerKeyword(mistypedIn text: String) -> String? {
        let keywords = Keywords.feature + Keywords.rule + Keywords.background + Keywords.outline + Keywords.scenario
            + Keywords.examples
        let lowered = text.lowercased()
        // Longest first, so `Scenario Outline` isn't taken for `Scenario`, nor `Examples` for `Example`.
        return keywords.sorted { $0.count > $1.count }.first { keyword in
            guard lowered.hasPrefix(keyword.lowercased()) else {
                return false
            }
            // `Featured`, say, is a word of its own.
            return lowered.dropFirst(keyword.count).first?.isLetter != true
        }
    }

    func requireFeature() throws {
        if feature == nil {
            throw failure("Expected a Feature: before anything but comments and tags.")
        }
    }
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespaces)
    }
}
