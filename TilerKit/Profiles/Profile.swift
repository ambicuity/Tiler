import Foundation

/// A named bundle of rules, shortcuts and behavior — e.g. Work, Coding, Meetings.
/// Layouts are a shared library; a profile may pick one as its default.
public struct Profile: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var defaultLayoutID: UUID?
    public var appRules: [AppRule]
    public var behavior: BehaviorSettings
    public var shortcuts: [ShortcutBinding]

    public init(
        id: UUID = UUID(),
        name: String,
        symbol: String = "person.crop.rectangle.stack",
        defaultLayoutID: UUID? = nil,
        appRules: [AppRule] = [],
        behavior: BehaviorSettings = BehaviorSettings(),
        shortcuts: [ShortcutBinding] = DefaultShortcuts.bindings()
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.defaultLayoutID = defaultLayoutID
        self.appRules = appRules
        self.behavior = behavior
        self.shortcuts = shortcuts
    }

    /// Suggested names and symbols offered when creating a profile.
    public static let suggestions: [(name: String, symbol: String)] = [
        ("Work", "briefcase"),
        ("Coding", "chevron.left.forwardslash.chevron.right"),
        ("Design", "paintpalette"),
        ("Meetings", "person.2"),
        ("Gaming", "gamecontroller"),
        ("Personal", "house"),
    ]

    public func combo(for command: TilerCommand) -> KeyCombo? {
        shortcuts.first { $0.command == command }?.combo
    }

    /// A copy with `combo` bound to `command` (or unbound when nil). Does not resolve
    /// conflicts; use `ShortcutConflictDetector.reassigning` for that.
    public func settingShortcut(_ combo: KeyCombo?, for command: TilerCommand) -> Profile {
        var copy = self
        var bindings = shortcuts.filter { $0.command != command }
        if let combo {
            bindings.append(ShortcutBinding(command: command, combo: combo))
        }
        copy.shortcuts = bindings
        return copy
    }

    /// A copy for "New Profile", with fresh identifiers.
    public func duplicated(name newName: String, symbol newSymbol: String) -> Profile {
        Profile(
            name: newName,
            symbol: newSymbol,
            defaultLayoutID: defaultLayoutID,
            appRules: appRules.map { rule in
                var copy = rule
                copy.id = UUID()
                return copy
            },
            behavior: behavior,
            shortcuts: shortcuts
        )
    }
}

extension Profile {
    private enum CodingKeys: String, CodingKey {
        case id, name, symbol, defaultLayoutID, appRules, behavior, shortcuts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            name: c.value(.name, default: "Profile"),
            symbol: c.value(.symbol, default: "person.crop.rectangle.stack"),
            defaultLayoutID: c.value(.defaultLayoutID, default: nil),
            appRules: c.elements(.appRules, default: []),
            behavior: c.value(.behavior, default: BehaviorSettings()),
            shortcuts: c.elements(.shortcuts, default: DefaultShortcuts.bindings())
        )
    }
}
