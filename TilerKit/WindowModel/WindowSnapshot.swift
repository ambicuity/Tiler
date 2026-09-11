import CoreGraphics

/// A value-type reading of a window's Accessibility attributes.
public struct WindowSnapshot: Equatable, Sendable {
    public var role: String?
    public var subrole: String?
    public var isMinimized: Bool
    public var isFullscreen: Bool
    public var isPositionSettable: Bool
    public var isSizeSettable: Bool
    public var frame: CGRect?
    public var bundleIdentifier: String?
    public var processIdentifier: Int32
    public var isAppHidden: Bool
    public var isOwnProcess: Bool

    public init(
        role: String? = "AXWindow",
        subrole: String? = "AXStandardWindow",
        isMinimized: Bool = false,
        isFullscreen: Bool = false,
        isPositionSettable: Bool = true,
        isSizeSettable: Bool = true,
        frame: CGRect? = CGRect(x: 0, y: 0, width: 800, height: 600),
        bundleIdentifier: String? = "com.example.app",
        processIdentifier: Int32 = 1,
        isAppHidden: Bool = false,
        isOwnProcess: Bool = false
    ) {
        self.role = role
        self.subrole = subrole
        self.isMinimized = isMinimized
        self.isFullscreen = isFullscreen
        self.isPositionSettable = isPositionSettable
        self.isSizeSettable = isSizeSettable
        self.frame = frame
        self.bundleIdentifier = bundleIdentifier
        self.processIdentifier = processIdentifier
        self.isAppHidden = isAppHidden
        self.isOwnProcess = isOwnProcess
    }
}
