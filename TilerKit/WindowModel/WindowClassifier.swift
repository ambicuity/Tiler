/// Why Tiler leaves a window alone.
public enum WindowIgnoreReason: String, Equatable, Sendable {
    case notAWindow, noFrame, minimized, fullscreen, hiddenApp
    case sheet, dialog, utilityPanel, systemWindow, notMovable, ownWindow

    /// User-facing, actionable message.
    public var message: String {
        switch self {
        case .notAWindow, .noFrame: "No movable window is currently active."
        case .minimized: "This window is minimized. Restore it from the Dock first."
        case .fullscreen: "This window is in full screen. Exit full screen to arrange it."
        case .hiddenApp: "This app is hidden. Show it to arrange its windows."
        case .sheet: "Sheets stay attached to their window."
        case .dialog: "Dialogs are left where the app put them."
        case .utilityPanel: "Panels and palettes are left where the app put them."
        case .systemWindow: "System windows can't be arranged."
        case .notMovable: "This window does not allow repositioning."
        case .ownWindow: "Tiler doesn't arrange its own windows."
        }
    }
}

public enum WindowClassification: Equatable, Sendable {
    case manageable(resizable: Bool)
    case ignored(WindowIgnoreReason)

    public var isManageable: Bool {
        if case .manageable = self { return true }
        return false
    }
}

/// Decides which windows Tiler may move. Pure, so every rule is unit tested.
public enum WindowClassifier {
    /// System UI processes whose windows are never touched.
    public static let systemBundleIdentifiers: Set<String> = [
        "com.apple.dock",
        "com.apple.WindowManager",
        "com.apple.notificationcenterui",
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
        "com.apple.Spotlight",
        "com.apple.loginwindow",
        "com.apple.screencaptureui",
    ]

    /// - Parameter explicit: true when the user asked for this window by shortcut, menu,
    ///   palette or Snap Mode. Explicit commands may also move dialogs, panels and windows
    ///   with unrecognised subroles (apps use these for main windows too); automatic
    ///   placement (rules, layouts, drag detection) stays strict.
    public static func classify(_ window: WindowSnapshot, explicit: Bool = false) -> WindowClassification {
        if window.isOwnProcess { return .ignored(.ownWindow) }
        if let bundle = window.bundleIdentifier, systemBundleIdentifiers.contains(bundle) {
            return .ignored(.systemWindow)
        }
        switch window.role {
        case "AXWindow": break
        case "AXSheet": return .ignored(.sheet)
        default: return .ignored(.notAWindow)
        }
        switch window.subrole {
        case nil, "AXStandardWindow": break
        case "AXDialog", "AXSystemDialog": if !explicit { return .ignored(.dialog) }
        case "AXFloatingWindow", "AXSystemFloatingWindow": if !explicit { return .ignored(.utilityPanel) }
        default: if !explicit { return .ignored(.notAWindow) }
        }
        if window.isAppHidden { return .ignored(.hiddenApp) }
        if window.isMinimized { return .ignored(.minimized) }
        if window.isFullscreen { return .ignored(.fullscreen) }
        guard let frame = window.frame, frame.width > 0, frame.height > 0 else { return .ignored(.noFrame) }
        guard window.isPositionSettable else { return .ignored(.notMovable) }
        return .manageable(resizable: window.isSizeSettable)
    }
}
