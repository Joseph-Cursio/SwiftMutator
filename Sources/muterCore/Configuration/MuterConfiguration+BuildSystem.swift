import Foundation

extension MuterConfiguration {
    var buildSystem: BuildSystem {
        if let explicitBuildSystem, explicitBuildSystem != .unknown {
            return explicitBuildSystem
        }
        return executablesBuildSystem
    }

    /// The build system whose own program `executable` is, by its file name. A script's isn't known, whatever
    /// `buildSystem` says it runs.
    var executablesBuildSystem: BuildSystem {
        guard let executableName = testCommandExecutable.components(separatedBy: "/").last?.trimmed else {
            return .unknown
        }

        return BuildSystem(rawValue: executableName)
    }

    /// Whether a run's exit status is `swift`'s or `xcodebuild`'s own, so that 0 can't come from a build that failed.
    /// A script's can, as when it pipes the test command's output to another, whatever `buildSystem` says it runs.
    var exitStatusIsTheTestCommandsOwn: Bool {
        executablesBuildSystem != .unknown
    }
}
