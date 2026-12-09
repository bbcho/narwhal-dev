@testable import NarwhalCore

/// The first candidate `focusCycleCandidatePlans` would offer from `focused`,
/// which defaults to the active Space's remembered window.
func cycledFocusTarget(in world: World, direction: FocusCycleDirection, from focused: WindowID? = nil) -> WindowID? {
    let focused = focused ?? world.activeSpace.flatMap { world.spaces[$0]?.focused }
    return focusCycleCandidates(
        windows: focusCycleWindows(in: world, focusedWindowID: focused),
        from: focused,
        direction: direction
    ).first
}
