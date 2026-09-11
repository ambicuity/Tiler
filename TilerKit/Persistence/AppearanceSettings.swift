/// How Tiler's own UI and overlays look. The accent color always follows the system.
public struct AppearanceSettings: Codable, Hashable, Sendable {
    public enum Theme: String, Codable, CaseIterable, Sendable {
        case system, light, dark

        public var title: String {
            switch self {
            case .system: "System"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
    }

    public enum PreviewStyle: String, Codable, CaseIterable, Sendable {
        /// Liquid Glass with a faint accent tint.
        case glass
        /// A high-contrast outline with no translucency.
        case outline

        public var title: String {
            switch self {
            case .glass: "Liquid Glass"
            case .outline: "Outline"
            }
        }
    }

    public enum MotionStyle: String, Codable, CaseIterable, Sendable {
        case native, reduced, off

        public var title: String {
            switch self {
            case .native: "Native"
            case .reduced: "Reduced"
            case .off: "Off"
            }
        }
    }

    public var theme: Theme
    public var previewStyle: PreviewStyle
    public var motion: MotionStyle
    public var showSizeInPreview: Bool
    public var showInDock: Bool
    public var showSettingsOnLaunch: Bool

    public init(
        theme: Theme = .system,
        previewStyle: PreviewStyle = .glass,
        motion: MotionStyle = .native,
        showSizeInPreview: Bool = true,
        showInDock: Bool = false,
        showSettingsOnLaunch: Bool = false
    ) {
        self.theme = theme
        self.previewStyle = previewStyle
        self.motion = motion
        self.showSizeInPreview = showSizeInPreview
        self.showInDock = showInDock
        self.showSettingsOnLaunch = showSettingsOnLaunch
    }
}

extension AppearanceSettings {
    private enum CodingKeys: String, CodingKey {
        case theme, previewStyle, motion, showSizeInPreview, showInDock, showSettingsOnLaunch
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppearanceSettings()
        self.init(
            theme: c.value(.theme, default: d.theme),
            previewStyle: c.value(.previewStyle, default: d.previewStyle),
            motion: c.value(.motion, default: d.motion),
            showSizeInPreview: c.value(.showSizeInPreview, default: d.showSizeInPreview),
            showInDock: c.value(.showInDock, default: d.showInDock),
            showSettingsOnLaunch: c.value(.showSettingsOnLaunch, default: d.showSettingsOnLaunch)
        )
    }
}
