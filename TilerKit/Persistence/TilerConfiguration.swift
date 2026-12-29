import Foundation

/// Everything Tiler persists. Local only — there is no account and no sync.
public struct TilerConfiguration: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var layouts: [Layout]
    public var profiles: [Profile]
    public var activeProfileID: UUID
    public var appearance: AppearanceSettings
    public var hasCompletedOnboarding: Bool
    public var diagnosticsEnabled: Bool

    public init(
        layouts: [Layout],
        profiles: [Profile],
        activeProfileID: UUID,
        appearance: AppearanceSettings = AppearanceSettings(),
        hasCompletedOnboarding: Bool = false,
        diagnosticsEnabled: Bool = false
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.layouts = layouts
        self.profiles = profiles
        self.activeProfileID = activeProfileID
        self.appearance = appearance
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.diagnosticsEnabled = diagnosticsEnabled
    }

    /// First-launch configuration: all presets, one profile, useful shortcuts.
    public static func makeDefault() -> TilerConfiguration {
        let layouts = LayoutPresets.makeDefaults()
        let layoutKeys = [KeyCodes.one, KeyCodes.two, KeyCodes.three]
        let favoriteBindings = zip(layouts.filter(\.isFavorite), layoutKeys).map { layout, key in
            ShortcutBinding(command: .applyLayout(layout.id), combo: KeyCombo(keyCode: key, modifiers: [.control, .option]))
        }
        let profile = Profile(name: "Default", shortcuts: DefaultShortcuts.bindings() + favoriteBindings)
        return TilerConfiguration(layouts: layouts, profiles: [profile], activeProfileID: profile.id)
    }

    public var activeProfile: Profile {
        profiles.first { $0.id == activeProfileID } ?? profiles.first ?? Profile(name: "Default")
    }

    public func layout(withID id: UUID) -> Layout? {
        layouts.first { $0.id == id }
    }

    public var favoriteLayouts: [Layout] {
        layouts.filter(\.isFavorite)
    }

    /// A copy with the active profile replaced by `transform(activeProfile)`.
    public func updatingActiveProfile(_ transform: (Profile) -> Profile) -> TilerConfiguration {
        var copy = self
        let updated = transform(activeProfile)
        if let index = copy.profiles.firstIndex(where: { $0.id == updated.id }) {
            copy.profiles[index] = updated
        } else {
            copy.profiles.append(updated)
            copy.activeProfileID = updated.id
        }
        return copy
    }

    /// Repairs references after import, migration or deletion:
    /// - at least one profile exists and the active id points at one;
    /// - shortcuts and default layouts never point at deleted layouts;
    /// - every rectangle lies on the display.
    /// App rules that reference a missing layout are kept (the UI flags them).
    public func validated() -> TilerConfiguration {
        var copy = self
        copy.schemaVersion = Self.currentSchemaVersion
        if copy.profiles.isEmpty {
            copy.profiles = [Profile(name: "Default")]
        }
        if !copy.profiles.contains(where: { $0.id == copy.activeProfileID }) {
            copy.activeProfileID = copy.profiles[0].id
        }
        copy.layouts = copy.layouts.map { layout in
            var l = layout
            l.regions = layout.regions.map { region in
                var r = region
                r.unitRect = region.unitRect.repaired
                return r
            }
            return l
        }
        let layoutIDs = Set(copy.layouts.map(\.id))
        copy.profiles = copy.profiles.map { profile in
            var p = profile
            p.shortcuts = p.shortcuts.filter { binding in
                if case let .applyLayout(id) = binding.command { return layoutIDs.contains(id) }
                return true
            }
            p.appRules = p.appRules.map { rule in
                guard case let .custom(unit) = rule.action else { return rule }
                var r = rule
                r.action = .custom(unit.repaired)
                return r
            }
            if let id = p.defaultLayoutID, !layoutIDs.contains(id) {
                p.defaultLayoutID = nil
            }
            return p
        }
        return copy
    }
}

extension TilerConfiguration {
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, layouts, profiles, activeProfileID, appearance
        case hasCompletedOnboarding, diagnosticsEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let profiles: [Profile] = c.elements(.profiles, default: [])
        self.init(
            layouts: c.elements(.layouts, default: LayoutPresets.makeDefaults()),
            profiles: profiles,
            activeProfileID: c.value(.activeProfileID, default: profiles.first?.id ?? UUID()),
            appearance: c.value(.appearance, default: AppearanceSettings()),
            hasCompletedOnboarding: c.value(.hasCompletedOnboarding, default: false),
            diagnosticsEnabled: c.value(.diagnosticsEnabled, default: false)
        )
    }
}
