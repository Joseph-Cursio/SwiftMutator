/// A `muter:` comment's word that is close to an operator's name but isn't one, which a run warns of: the word and
/// what follows it count as the comment's reason, so the comment can leave out more operators' mutants than meant, or
/// fewer.
struct MisspelledOperator: Equatable, Sendable {
    /// The file's path, as reports give a mutant's.
    let path: String
    /// The line its comment starts on.
    let line: Int
    let written: String
    let closest: MutationOperator.Id
}
