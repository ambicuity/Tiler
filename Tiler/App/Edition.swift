import Foundation

/// Differences between the two editions that the UI has to explain. The direct download
/// moves windows through Accessibility; the Mac App Store edition is sandboxed and moves
/// them through Apple's Shortcuts (see Tiler/StoreEdition).
enum Edition {
    #if APP_STORE
    /// For rules and layouts imported from the direct download.
    static let titleFilterNote = "This edition can't read window titles. Clear this field so it applies to every window."
    static let setupPaneTitle = "Setup"
    static let setupPaneSymbol = "square.stack.3d.up"
    static let supportsWindowTitles = false
    static let supportsRestoreOnUnsnap = false
    static let canReadNativeTiling = false

    static let statusTitle = "Setup Required"
    static let readyDetail = "Shortcut ready"
    static let missingDetail = "Setup needed"
    static let setupTitle = "Finish setting up Tiler to arrange windows."
    static let setupExplanation = "Tiler moves windows through Apple's Shortcuts app. It never reads what's inside them and needs no network access."
    static let setupButton = "Set Up Shortcut"
    static let setupHint = "Asks for permission to use Shortcuts, then offers the Tiler shortcut. Tiler notices the change automatically."
    static let noticeTitle = "Finish setting up Tiler"
    static let noticeMessage = "Tiler moves windows through the Tiler shortcut. Snapping is paused until it's added and allowed. Your settings are kept."
    static let toast = "Finish setting up Tiler to arrange windows."
    static let grantedMessage = "The Tiler shortcut is installed and allowed. Keep it in the Shortcuts app, named “Tiler”."
    static let missingMessage = "Allow Tiler to use Shortcuts, then add the Tiler shortcut. Tiler notices the change automatically."
    static let offTitle = "Tiler isn't set up yet"
    static let whyHeader = "How Tiler moves windows"
    static let whyTitle = "Tiler works with Shortcuts"
    static let whyMessage = "App Store apps can't move other apps' windows directly, so Tiler asks Apple's Shortcuts app to do it."
    static let whySymbolText = "Only the app's name, the window's number and its new position and size are passed to the shortcut."
    static let permissions = "Tiler asks for nothing else."
    static let grantTitle = "Add the Tiler shortcut"
    static let grantMessage = "Allow Tiler to use Shortcuts when macOS asks, then click Add Shortcut. Come straight back here. Tiler notices by itself."
    static let waiting = "Waiting for the shortcut…"
    static let grantSymbol = "square.stack.3d.up"
    static let searchTitle = "Shortcut setup"
    #else
    static let titleFilterNote = ""
    static let setupPaneTitle = "Accessibility"
    static let setupPaneSymbol = "accessibility"
    static let supportsWindowTitles = true
    static let supportsRestoreOnUnsnap = true
    static let canReadNativeTiling = true

    static let statusTitle = "Accessibility Required"
    static let readyDetail = "Accessibility granted"
    static let missingDetail = "Accessibility access needed"
    static let setupTitle = "Give Tiler permission to arrange windows."
    static let setupExplanation = "Tiler uses Accessibility access only to find and reposition windows. It never reads what's inside them and needs no network access."
    static let setupButton = "Open Accessibility Settings"
    static let setupHint = "Opens System Settings. Tiler notices the change automatically."
    static let noticeTitle = "Give Tiler permission to arrange windows"
    static let noticeMessage = "Tiler needs Accessibility access to move and resize windows. Snapping is paused until access is granted — your settings are kept."
    static let toast = "Give Tiler permission to arrange windows."
    static let grantedMessage = "Accessibility permission is granted. Tiler resumes automatically if it is ever removed and restored."
    static let missingMessage = "Give Tiler permission to arrange windows. Tiler notices the change automatically — no restart needed."
    static let offTitle = "Accessibility access is off"
    static let whyHeader = "Why Tiler needs access"
    static let whyTitle = "Tiler needs one permission"
    static let whyMessage = "Tiler needs Accessibility permission to detect and reposition application windows."
    static let whySymbolText = "Tiler never reads document or window contents — only where windows are and how big they are."
    static let permissions = "Tiler asks for nothing else."
    static let grantTitle = "Turn on Tiler in Accessibility"
    static let grantMessage = "In System Settings › Privacy & Security › Accessibility, switch on Tiler. You can come straight back here — Tiler notices by itself."
    static let waiting = "Waiting for permission…"
    static let grantSymbol = "accessibility"
    static let searchTitle = "Accessibility permission"
    #endif
}
