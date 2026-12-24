/// Names that tell what a closure is for, by what it is passed to or its label there.
enum ClosureNames {
    /// What is called with an unlabeled closure that is run for what it does, or for a value that is no view.
    static let actionsCallees: Set = [
        "AsyncStream", "AsyncThrowingStream", "Deferred", "Future", "Task",
        "onAppear", "onChange", "onChanged", "onCommand", "onContinueUserActivity", "onContinuousHover",
        "onCopyCommand", "onCutCommand", "onDelete", "onDeleteCommand", "onDisappear", "onDrag", "onDrop", "onEnded",
        "onExitCommand", "onGeometryChange", "onHover", "onInsert", "onKeyPress", "onLongPressGesture",
        "onModifierKeysChanged", "onMove", "onMoveCommand", "onOpenURL", "onPasteCommand", "onPencilDoubleTap",
        "onPencilSqueeze", "onPlayPauseCommand", "onPreferenceChange", "onReceive", "onScrollGeometryChange",
        "onScrollPhaseChange", "onScrollTargetVisibilityChange", "onScrollVisibilityChange", "onSubmit",
        "onTapGesture", "refreshable", "task",
    ]

    /// The labels of such a closure, whatever is called.
    static let actionsLabels: Set = [
        "onCommit", "onCompletion", "onDecrement", "onDismiss", "onEditingChanged", "onIncrement", "onPressingChanged",
        "perform", "primaryAction",
    ]

    /// SwiftUI's methods that take a view builder's closure.
    static let buildersMethods: Set = [
        "alert", "background", "confirmationDialog", "contextMenu", "fullScreenCover", "inspector", "mask",
        "navigationDestination", "overlay", "popover", "safeAreaBar", "safeAreaInset", "sheet", "swipeActions",
        "tabItem", "toolbar",
    ]
}
