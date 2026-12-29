import AppKit

/// macOS 15+ has its own "drag windows to screen edges to tile". When it is on, macOS and
/// Tiler both react to the same drag. Tiler reads the setting (it never changes another
/// app's preferences) and guides the user to System Settings › Desktop & Dock.
enum NativeTiling {
    static let desktopSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")!
    private static let domainName = "com.apple.WindowManager"

    /// Absent keys mean the system default, which is *on*.
    static var isEdgeDragTilingEnabled: Bool {
        // The sandbox hides this setting; assuming "on" would show a warning nobody could clear.
        guard Edition.canReadNativeTiling else { return false }
        let domain = domainName as CFString
        CFPreferencesAppSynchronize(domain)
        let edge = CFPreferencesCopyAppValue("EnableTilingByEdgeDrag" as CFString, domain) as? Bool ?? true
        let top = CFPreferencesCopyAppValue("EnableTopTilingByEdgeDrag" as CFString, domain) as? Bool ?? true
        return edge || top
    }

    static func openDesktopSettings() {
        NSWorkspace.shared.open(desktopSettingsURL)
    }
}
