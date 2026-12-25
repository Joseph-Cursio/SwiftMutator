import Rainbow

extension MutationOperator.Id {
    /// The swap range operator's documentation.
    var swapRangeDocumentation: String {
        """

        \("Swap Range Operator".bold)

        This operator will swap the range operators in your code based on this table:

        +-------------------+------------------+
        | Original Operator | Changed Operator |
        +-------------------+------------------+
        |       \(" ... ".onCodeEscape)       |       \(" ..< ".onCodeEscape)      |
        |       \(" ..< ".onCodeEscape)       |       \(" ... ".onCodeEscape)      |
        +-------------------+------------------+

        The two make ranges of different types, so a range is swapped only where Swift takes either: what a \
        \("for".onCodeEscape) loop goes through, a subscript, a \("case".onCodeEscape) pattern, what a member such \
        as \("contains".onCodeEscape) or \("map".onCodeEscape) is called on, and a few calls, such as \
        \("Array(0..<count)".onCodeEscape).
        A range with one end, as \("2...".onCodeEscape), is left alone.

        The purpose of this operator is to highlight whether your tests check where a range ends.

        \("Mutating a range".bold)

        \(
            """
            \("for".asKeyword) page \("in".asKeyword) \("1".asTypeDeclaration)...pageCount {
                \("// something happens here".asComment)
            }
            """.onCodeBlock
        )

        becomes

        \(
            """
            \("for".asKeyword) page \("in".asKeyword) \("1".asTypeDeclaration)..<pageCount {
                \("// something happens here".asComment)
            }
            """.onCodeBlock
        )
        """
    }
}
