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
            DecodingIssues.record()
            Log.persistence.error(
                "Invalid value for '\(key.stringValue, privacy: .public)'; using default. \(String(describing: error), privacy: .public)"
            )
            return defaultValue()
        }
    }

    /// Decodes an array, skipping only the elements this version cannot read, so one bad
    /// layout, rule or shortcut never discards the rest.
    func elements<T: Decodable>(_ key: Key, default defaultValue: @autoclosure () -> [T]) -> [T] {
        let decoded: [SkippableElement<T>]? = value(key, default: nil)
        return decoded?.compactMap(\.value) ?? defaultValue()
    }
}

private struct SkippableElement<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        do {
            value = try Value(from: decoder)
        } catch {
            DecodingIssues.record()
            Log.persistence.error("Skipped an unreadable entry: \(String(describing: error), privacy: .public)")
            value = nil
        }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
