import CoreGraphics

/// Bounded frame history for Undo and Restore.
///
/// - `undo` returns windows to where they were before the most recent Tiler placement.
/// - `originalFrame` remembers the frame a window had *before Tiler first touched it*,
///   so Restore can return it to its untiled size.
///
/// Both stores are capped so memory stays flat no matter how long Tiler runs.
public struct WindowHistory<Key: Hashable> {
    public struct Entry {
        public let key: Key
        public let frame: CGRect
    }

    public let limit: Int
    public private(set) var undoStack: [Entry] = []
    private var originals: [Key: CGRect] = [:]
    private var originalOrder: [Key] = []

    public init(limit: Int = 40) {
        self.limit = max(1, limit)
    }

    public var canUndo: Bool { !undoStack.isEmpty }

    /// Call right before Tiler moves a window.
    public mutating func record(_ key: Key, previousFrame: CGRect) {
        undoStack.append(Entry(key: key, frame: previousFrame))
        if undoStack.count > limit {
            undoStack.removeFirst(undoStack.count - limit)
        }
        guard originals[key] == nil else { return }
        originals[key] = previousFrame
        originalOrder.append(key)
        if originalOrder.count > limit {
            let evicted = originalOrder.removeFirst()
            originals[evicted] = nil
        }
    }

    /// The user moved or resized the window since Tiler last placed it: that frame
    /// becomes the one Restore returns to.
    public mutating func recapture(_ key: Key, frame: CGRect) {
        if originals[key] == nil {
            originalOrder.append(key)
            if originalOrder.count > limit {
                originals[originalOrder.removeFirst()] = nil
            }
        }
        originals[key] = frame
    }

    public mutating func popUndo() -> Entry? {
        undoStack.popLast()
    }

    public func originalFrame(for key: Key) -> CGRect? {
        originals[key]
    }

    /// Forget a window's original frame (after Restore, or when it closes).
    public mutating func forget(_ key: Key) {
        originals[key] = nil
        originalOrder.removeAll { $0 == key }
        undoStack.removeAll { $0.key == key }
    }
}
