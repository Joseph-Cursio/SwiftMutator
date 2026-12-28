extension MutationTestObserver {
    /// What a test plan's events say, as they're made or checked.
    func handleTestPlanEvent(_ event: RunEvent) {
        switch event {
        case let .testPlanFileCreated(created):
            logger.testPlanFileCreated(created)

        case .muterMutationTestPlanLoaded:
            logger.muterMutationTestPlanLoaded()

        case .testPlanSourcesUnchecked:
            logger.testPlanSourcesUnchecked()

        case let .testPlanSourcesDiffer(changes):
            logger.testPlanSourcesDiffer(changes)

        case let .testPlanFilesBuiltOutsideDiffer(changes):
            logger.testPlanFilesBuiltOutsideDiffer(changes)

        case let .testPlanUntestedFilesChanged(changes):
            logger.testPlanUntestedFilesChanged(changes)

        case let .testPlanChangesWaived(paths):
            logger.testPlanChangesWaived(paths)

        case let .testPlanCopyEdited(paths):
            logger.testPlanCopyEdited(paths)

        case let .testPlanCopyResolutionChanged(changes, reusing):
            logger.testPlanCopyResolutionChanged(changes, reusing: reusing)

        default:
            break
        }
    }
}
