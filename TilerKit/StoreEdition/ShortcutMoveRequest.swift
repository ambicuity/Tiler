import CoreGraphics
import Foundation

/// What the Mac App Store edition sends to its companion shortcut: put window number
/// `index` of `appName` at `frame`. The keys match Scripts/make-shortcut.py.
public struct ShortcutMoveRequest: Equatable, Sendable {
    public let appName: String
    /// 1 is the app's front window.
    public let index: Int
    /// Canonical points: origin at the top left of the main display.
    public let frame: CGRect

    public init(appName: String, index: Int, frame: CGRect) {
        self.appName = appName
        self.index = index
        self.frame = frame
    }

    private struct Payload: Encodable {
        let app: String
        let index, x, y, w, h: Int
    }

    public func json() throws -> String {
        let payload = Payload(
            app: appName, index: index,
            x: Int(frame.minX.rounded()), y: Int(frame.minY.rounded()),
            w: Int(frame.width.rounded()), h: Int(frame.height.rounded())
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(payload), as: UTF8.self)
    }

    /// A window's place, front to back and starting at 1, among the windows Shortcuts finds
    /// by app name. Two running apps can share a name, and Shortcuts lists them together, so
    /// `pids` holds every process with the target's name.
    public static func index(of id: UInt32, pids: Set<Int32>, in order: [(id: UInt32, pid: Int32)]) -> Int? {
        order.filter { pids.contains($0.pid) }.firstIndex { $0.id == id }.map { $0 + 1 }
    }
}

/// The window list doesn't say which windows are sheets, so judge by the frame: a sheet is
/// centered on a larger window of the same app directly behind it.
public enum SheetHeuristic {
    static let centerTolerance: Double = 2

    public static func isSheet(_ window: CGRect, over parent: CGRect) -> Bool {
        window.width < parent.width && window.height < parent.height
            && abs(window.midX - parent.midX) <= centerTolerance
            && window.minY >= parent.minY && window.maxY <= parent.maxY
    }
}

/// The window list doesn't say which windows are full screen, so judge by the frame.
public enum FullscreenHeuristic {
    /// Taller than the menu bar and camera housing on every current Mac.
    static let topInsetLimit: Double = 60
    static let tolerance: Double = 1

    public static func isFullscreen(_ window: CGRect, displayFrame: CGRect, visibleFrame: CGRect) -> Bool {
        let fillsWidth = abs(window.minX - displayFrame.minX) <= tolerance && abs(window.width - displayFrame.width) <= tolerance
        let reachesBottom = abs(window.maxY - displayFrame.maxY) <= tolerance
        let startsNearTop = window.minY - displayFrame.minY <= topInsetLimit
        guard fillsWidth, reachesBottom, startsNearTop else { return false }
        // Ordinary windows are kept clear of the menu bar and the Dock.
        let coversMenuBar = window.minY < visibleFrame.minY - tolerance / 2
        let coversDock = window.maxY > visibleFrame.maxY + tolerance
        return coversMenuBar || coversDock
    }
}
