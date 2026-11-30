/// Why `mutate-without-running` won't make the test plan again: the copy it would remove, the last plan's, holds files
/// with mutants that differ from what that plan recorded of them (`mutatedFiles`), as after a fix by hand. Nothing was
/// copied or removed. `--discard-fixes` lets it remove them. Exits as a refused test plan does, with 7.
struct PlanCopyFixedByHand: Error, Equatable, CustomStringConvertible {
    /// The copy, as the plan-made message names it: relative to the project folder, or in full.
    let copy: String
    /// The files that differ, by their paths relative to the copy, sorted.
    let files: [String]

    var description: String {
        let one = files.count == 1
        let named = files.prefix(ResumeRefusal.changedFilesNamed)
        let others = files.count - named.count
        let list = named.map { "  - \($0)" } + (others > 0 ? ["  - and \(others) more"] : [])
        return (
            [
                "SwiftMutator won't make the test plan again: its copy, \(copy), holds \(files.count) file"
                    + "\(one ? "" : "s") with mutants that \(one ? "differs" : "differ") from what "
                    + "`swift-mutator mutate-without-running` wrote, as a fix by hand would, and making the plan "
                    + "again would remove \(one ? "it" : "them"):",
            ] + list + [
                "Test the plan first, or keep the fixes elsewhere, then make the plan again with --discard-fixes. "
                    + "Nothing was copied or removed.",
            ]
        ).joined(separator: "\n")
    }
}
