import Foundation

extension XcodeBuildCoverage {
    /// How many of the project's lines the tests could run and ran, the files without coverage, and every file the
    /// report names, by their path in the project.
    struct LineCoverage {
        let lines: Int
        let coveredLines: Int
        let filesWithoutCoverage: [FilePath]
        let files: [FilePath]

        /// The share of the project's lines the tests ran, rounded down.
        var percent: Int {
            lines > 0 ? coveredLines * 100 / lines : 0
        }

        /// This coverage with that of `others`, files it doesn't name, each at or below `coverageThreshold` without
        /// coverage.
        func adding(
            _ others: [(path: FilePath, lines: LLVMCoverage.Lines)],
            coverageThreshold: Double
        ) -> Self {
            Self(
                lines: lines + others.map(\.lines.count).reduce(0, +),
                coveredLines: coveredLines + others.map(\.lines.covered).reduce(0, +),
                filesWithoutCoverage: (filesWithoutCoverage + others
                    .filter {
                        ProjectSourceFiles.hasNoCoverage(
                            covered: $0.lines.covered,
                            of: $0.lines.count,
                            threshold: coverageThreshold
                        )
                    }
                    .map(\.path)).sorted(),
                files: Set(files + others.map(\.path)).sorted()
            )
        }
    }
}
