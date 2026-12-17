@testable import muterCore

extension CommandResult {
    /// What `swift package describe --type json` gives for the package in `folder`, which uses no other package.
    static func describing(_ folder: String) -> Self {
        Self(
            status: 0,
            endedBySignal: false,
            output: #"{"path": "\#(folder)", "dependencies": [], "targets": []}"#,
            errors: ""
        )
    }
}
