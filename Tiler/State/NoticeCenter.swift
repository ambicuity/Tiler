import AppKit
import Observation

/// Actionable messages shown in the menu bar popover and Overview, plus short toasts for
/// immediate feedback after a keyboard command.
@MainActor
@Observable
final class NoticeCenter {
    enum Kind: Equatable {
        case error, warning, info

        var symbol: String {
            switch self {
            case .error: "exclamationmark.octagon"
            case .warning: "exclamationmark.triangle"
            case .info: "info.circle"
            }
        }
    }

    enum Action: Equatable {
        case openAccessibilitySettings
        case restoreParkedWindows(displayUUID: String)
        case openSettings(SettingsPane)
        case openDesktopSettings

        var title: String {
            switch self {
            case .openAccessibilitySettings: "Open Accessibility Settings"
            case .openDesktopSettings: "Open Desktop & Dock Settings"
            case .restoreParkedWindows: "Restore Now"
            case let .openSettings(pane): "Open \(pane.title)"
            }
        }
    }

    struct Notice: Identifiable, Equatable {
        /// Also the de-duplication key: posting the same id replaces the old notice.
        let id: String
        let kind: Kind
        let title: String
        let message: String
        let action: Action?
    }

    static let limit = 5

    private(set) var notices: [Notice] = []
    @ObservationIgnored var onToast: ((String, String) -> Void)?

    func post(_ notice: Notice) {
        notices = [notice] + notices.filter { $0.id != notice.id }
        if notices.count > Self.limit {
            notices = Array(notices.prefix(Self.limit))
        }
    }

    func dismiss(_ id: String) {
        notices = notices.filter { $0.id != id }
    }

    /// Brief on-screen feedback, also announced to VoiceOver.
    func toast(_ message: String, symbol: String = "info.circle") {
        onToast?(message, symbol)
    }
}

extension NoticeCenter.Notice {
    static let accessibilityID = "accessibility"

    static let accessibilityRequired = NoticeCenter.Notice(
        id: accessibilityID,
        kind: .error,
        title: "Give Tiler permission to arrange windows",
        message: "Tiler needs Accessibility access to move and resize windows. Snapping is paused until access is granted — your settings are kept.",
        action: .openAccessibilitySettings
    )
}
