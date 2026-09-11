import Foundation

extension KeyedDecodingContainer {
    /// Decodes a value, falling back to `defaultValue` when the key is absent or invalid.
    ///
    /// Settings files written by older (or newer) versions may lack keys or carry values
    /// this version cannot read. Falling back per field keeps the rest of the user's
    /// configuration intact; invalid values are logged, never silently ignored.
    func value<T: Decodable>(_ key: Key, default defaultValue: @autoclosure () -> T) -> T {
        do {
            return try decodeIfPresent(T.self, forKey: key) ?? defaultValue()
        } catch {
            Log.persistence.error(
                "Invalid value for '\(key.stringValue, privacy: .public)'; using default. \(String(describing: error), privacy: .public)"
            )
            return defaultValue()
        }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
