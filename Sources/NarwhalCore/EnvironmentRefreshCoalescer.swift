public enum EnvironmentRefreshReason: Equatable, CustomStringConvertible, Sendable {
    case windowOpened(WindowID)
    case windowClosed(WindowID)
    case displayChanged
    case displaySettled
    case spaceSettled
    case spaceTransitionEnded
    /// Follows a finished Space switch: tiles laid out while that Space was
    /// hidden may predate a display change, so they are re-fitted.
    case spaceRefit
    case tiledBorderTargetMismatch(WindowID)
    case windowRestored(WindowID)

    public var description: String {
        switch self {
        case .windowOpened(let id):
            return "window opened \(id.description)"
        case .windowClosed(let id):
            return "window closed \(id.description)"
        case .displayChanged:
            return "display changed"
        case .displaySettled:
            return "display settled"
        case .spaceSettled:
            return "space settled"
        case .spaceTransitionEnded:
            return "space transition ended"
        case .spaceRefit:
            return "space refit"
        case .tiledBorderTargetMismatch(let id):
            return "tiled border target mismatch \(id.description)"
        case .windowRestored(let id):
            return "window restored \(id.description)"
        }
    }
}

public struct CoalescedEnvironmentRefresh: Equatable, CustomStringConvertible, Sendable {
    public let generation: UInt64
    public let reasons: [EnvironmentRefreshReason]

    public init(generation: UInt64, reasons: [EnvironmentRefreshReason]) {
        self.generation = generation
        self.reasons = reasons
    }

    public var description: String {
        guard reasons.count != 1 else {
            return reasons[0].description
        }
        return "\(reasons.count) coalesced events: \(reasons.map(\.description).joined(separator: ", "))"
    }
}

public struct EnvironmentRefreshCoalescerState: Equatable, Sendable {
    public let nextGeneration: UInt64
    public let pending: CoalescedEnvironmentRefresh?

    public init(nextGeneration: UInt64, pending: CoalescedEnvironmentRefresh?) {
        self.nextGeneration = nextGeneration
        self.pending = pending
    }

    public static let empty = EnvironmentRefreshCoalescerState(nextGeneration: 1, pending: nil)
}

public struct EnvironmentRefreshSchedule: Equatable, Sendable {
    public let state: EnvironmentRefreshCoalescerState
    public let request: CoalescedEnvironmentRefresh

    public init(state: EnvironmentRefreshCoalescerState, request: CoalescedEnvironmentRefresh) {
        self.state = state
        self.request = request
    }
}

public enum EnvironmentRefreshTimerDecision: Equatable, Sendable {
    case run(CoalescedEnvironmentRefresh)
    case stale(pending: CoalescedEnvironmentRefresh?)
    case idle
}

public struct EnvironmentRefreshTimerResult: Equatable, Sendable {
    public let state: EnvironmentRefreshCoalescerState
    public let decision: EnvironmentRefreshTimerDecision

    public init(state: EnvironmentRefreshCoalescerState, decision: EnvironmentRefreshTimerDecision) {
        self.state = state
        self.decision = decision
    }
}

public enum EnvironmentRefreshCompletionDecision: Equatable, Sendable {
    case cleared(CoalescedEnvironmentRefresh)
    case retained(CoalescedEnvironmentRefresh)
    case stale(pending: CoalescedEnvironmentRefresh?)
    case idle
}

public struct EnvironmentRefreshCompletionResult: Equatable, Sendable {
    public let state: EnvironmentRefreshCoalescerState
    public let decision: EnvironmentRefreshCompletionDecision

    public init(state: EnvironmentRefreshCoalescerState, decision: EnvironmentRefreshCompletionDecision) {
        self.state = state
        self.decision = decision
    }
}

public func scheduleEnvironmentRefresh(
    _ reason: EnvironmentRefreshReason,
    in state: EnvironmentRefreshCoalescerState
) -> EnvironmentRefreshSchedule {
    // A request retained across partial snapshots keeps each reason once.
    let pendingReasons = state.pending?.reasons ?? []
    let request = CoalescedEnvironmentRefresh(
        generation: state.nextGeneration,
        reasons: pendingReasons.contains(reason) ? pendingReasons : pendingReasons + [reason]
    )
    return EnvironmentRefreshSchedule(
        state: EnvironmentRefreshCoalescerState(
            nextGeneration: state.nextGeneration + 1,
            pending: request
        ),
        request: request
    )
}

public func fireEnvironmentRefreshTimer(
    generation: UInt64,
    in state: EnvironmentRefreshCoalescerState
) -> EnvironmentRefreshTimerResult {
    guard let pending = state.pending else {
        return EnvironmentRefreshTimerResult(state: state, decision: .idle)
    }
    guard pending.generation == generation else {
        return EnvironmentRefreshTimerResult(state: state, decision: .stale(pending: pending))
    }
    return EnvironmentRefreshTimerResult(state: state, decision: .run(pending))
}

public func completeEnvironmentRefresh(
    generation: UInt64,
    snapshotComplete: Bool,
    in state: EnvironmentRefreshCoalescerState
) -> EnvironmentRefreshCompletionResult {
    guard let pending = state.pending else {
        return EnvironmentRefreshCompletionResult(state: state, decision: .idle)
    }
    guard pending.generation == generation else {
        return EnvironmentRefreshCompletionResult(state: state, decision: .stale(pending: pending))
    }
    guard snapshotComplete else {
        return EnvironmentRefreshCompletionResult(state: state, decision: .retained(pending))
    }

    return EnvironmentRefreshCompletionResult(
        state: EnvironmentRefreshCoalescerState(nextGeneration: state.nextGeneration, pending: nil),
        decision: .cleared(pending)
    )
}

public struct EnvironmentRefreshPolicy: Equatable, Sendable {
    public let preserveSpaceLayouts: Bool
    public let reconciliationMode: EnvironmentReconciliationMode
    public let persistRestore: Bool
    public let applyPendingTileRules: Bool
    public let scheduleDeferredCleanup: Bool
    public let scheduleSpaceRefit: Bool
    public let reflowTiledLayout: Bool

    fileprivate init(
        preserveSpaceLayouts: Bool,
        reconciliationMode: EnvironmentReconciliationMode,
        persistRestore: Bool,
        applyPendingTileRules: Bool,
        scheduleDeferredCleanup: Bool,
        scheduleSpaceRefit: Bool,
        reflowTiledLayout: Bool
    ) {
        self.preserveSpaceLayouts = preserveSpaceLayouts
        self.reconciliationMode = reconciliationMode
        self.persistRestore = persistRestore
        self.applyPendingTileRules = applyPendingTileRules
        self.scheduleDeferredCleanup = scheduleDeferredCleanup
        self.scheduleSpaceRefit = scheduleSpaceRefit
        self.reflowTiledLayout = reflowTiledLayout
    }
}

public func environmentRefreshPolicy(
    for reasons: [EnvironmentRefreshReason],
    duringSpaceTransition: Bool
) -> EnvironmentRefreshPolicy {
    let preserveSpaceLayouts = duringSpaceTransition
        || reasons.contains(.displayChanged)
        || reasons.contains(.spaceSettled)
        || reasons.contains(.spaceTransitionEnded)

    let displayTopologySettled = reasons.contains(.displaySettled) && !preserveSpaceLayouts
    // An unminimized window returns to its kept slot, which may have moved meanwhile.
    let windowRestored = reasons.contains { reason in
        if case .windowRestored = reason { return true }
        return false
    }

    return EnvironmentRefreshPolicy(
        preserveSpaceLayouts: preserveSpaceLayouts,
        reconciliationMode: preserveSpaceLayouts
            ? .preserveLayouts
            : displayTopologySettled ? .displayTopologySettled : .activeWorkspaceCleanup,
        persistRestore: !preserveSpaceLayouts && !reasons.contains(.displaySettled),
        applyPendingTileRules: !preserveSpaceLayouts,
        scheduleDeferredCleanup: reasons.contains(.displayChanged),
        scheduleSpaceRefit: reasons.contains(.spaceTransitionEnded),
        reflowTiledLayout: displayTopologySettled
            || ((windowRestored || reasons.contains(.spaceRefit)) && !preserveSpaceLayouts)
    )
}
