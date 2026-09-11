import Foundation

public enum DisplayMove: String, Codable, CaseIterable, Sendable {
    case next, previous, left, right, up, down

    public var title: String {
        switch self {
        case .next: "Next Display"
        case .previous: "Previous Display"
        case .left: "Display on the Left"
        case .right: "Display on the Right"
        case .up: "Display Above"
        case .down: "Display Below"
        }
    }
}

/// The single command vocabulary. Keyboard shortcuts, the menu bar, the command palette,
/// Snap Mode and settings buttons all execute these through `CommandExecutor`.
public enum TilerCommand: Codable, Hashable, Sendable {
    case snap(SnapRegion)
    case center
    case makeLarger
    case makeSmaller
    case moveToEdge(Direction)
    case moveToDisplay(DisplayMove)
    case restore
    case undo
    case applyLayout(UUID)
    case nextLayout
    case previousLayout
    case snapMode
    case commandPalette
    case togglePause
    case openMenu
    case openSettings

    /// Stable string id, used for accessibility identifiers and diagnostics.
    public var id: String {
        switch self {
        case let .snap(region): "snap.\(region.rawValue)"
        case .center: "center"
        case .makeLarger: "size.larger"
        case .makeSmaller: "size.smaller"
        case let .moveToEdge(direction): "edge.\(direction.rawValue)"
        case let .moveToDisplay(move): "display.\(move.rawValue)"
        case .restore: "restore"
        case .undo: "undo"
        case let .applyLayout(id): "layout.\(id.uuidString)"
        case .nextLayout: "layout.next"
        case .previousLayout: "layout.previous"
        case .snapMode: "snapMode"
        case .commandPalette: "palette"
        case .togglePause: "pause"
        case .openMenu: "menu"
        case .openSettings: "settings"
        }
    }

    /// Commands that act on a window (and therefore need Accessibility permission).
    public var targetsWindow: Bool {
        switch self {
        case .snap, .center, .makeLarger, .makeSmaller, .moveToEdge, .moveToDisplay, .restore, .undo:
            true
        case .applyLayout, .nextLayout, .previousLayout:
            true
        case .snapMode, .commandPalette, .togglePause, .openMenu, .openSettings:
            false
        }
    }
}
