import Foundation

public enum RuleTrigger: String, Codable, CaseIterable, Sendable {
    /// The first window after the app launches.
    case onLaunch
    /// Every new window the app opens (including the first).
    case everyNewWindow

    public var title: String {
        switch self {
        case .onLaunch: "On Launch"
        case .everyNewWindow: "Every New Window"
        }
    }
}

public enum RuleAction: Codable, Hashable, Sendable {
    case snap(SnapRegion)
    /// Apply a whole layout when the app's window appears.
    case layout(UUID)
    case custom(UnitRect)
}

/// "Always put Safari on Display 1, right half."
public struct AppRule: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var isEnabled: Bool
    public var bundleIdentifier: String
    public var appName: String
    public var titleMatch: TitleMatch?
    public var trigger: RuleTrigger
    public var action: RuleAction
    public var display: DisplayTarget

    public init(
        id: UUID = UUID(),
        isEnabled: Bool = true,
        bundleIdentifier: String,
        appName: String,
        titleMatch: TitleMatch? = nil,
        trigger: RuleTrigger = .onLaunch,
        action: RuleAction = .snap(.leftHalf),
        display: DisplayTarget = .main
    ) {
        self.id = id
        self.isEnabled = isEnabled
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.titleMatch = titleMatch
        self.trigger = trigger
        self.action = action
        self.display = display
    }
}

/// The event a rule is evaluated against.
public enum RuleEvent: Sendable {
    case firstWindowAfterLaunch
    case newWindow
}

/// Runs rules top to bottom; the first enabled match wins.
public enum AppRuleMatcher {
    public static func firstMatch(
        in rules: [AppRule],
        bundleIdentifier: String,
        title: String?,
        event: RuleEvent
    ) -> AppRule? {
        rules.first { rule in
            guard rule.isEnabled, rule.bundleIdentifier == bundleIdentifier else { return false }
            guard rule.titleMatch?.matches(title) ?? true else { return false }
            switch (event, rule.trigger) {
            case (.firstWindowAfterLaunch, _): return true
            case (.newWindow, .everyNewWindow): return true
            case (.newWindow, .onLaunch): return false
            }
        }
    }
}
