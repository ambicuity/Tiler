import Synchronization

/// Counts values that decoding had to skip or replace, so callers can keep the original
/// file and tell the user. Task-local because keyed containers can't reach `userInfo`.
public final class DecodingIssues: Sendable {
    @TaskLocal static var current: DecodingIssues?

    private let total = Mutex(0)

    /// Runs `body` and returns its result with the number of values it couldn't read.
    public static func counting<T>(_ body: () throws -> T) rethrows -> (value: T, issues: Int) {
        let recorder = DecodingIssues()
        let value = try $current.withValue(recorder) { try body() }
        return (value, recorder.total.withLock { $0 })
    }

    static func record() {
        current?.total.withLock { $0 += 1 }
    }
}
