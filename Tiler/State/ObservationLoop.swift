import Observation

/// Re-runs `body` whenever any observable property it reads changes. Event driven:
/// nothing runs until a tracked value actually changes.
@MainActor
func observeContinuously(_ body: @escaping @MainActor @Sendable () -> Void) {
    withObservationTracking {
        body()
    } onChange: {
        Task { @MainActor in observeContinuously(body) }
    }
}
