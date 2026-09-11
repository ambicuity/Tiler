/// Why a chord cannot simply be assigned.
public enum ShortcutConflict: Equatable, Sendable {
    case none
    /// Needs ⌃, ⌥ or ⌘ (or an F-key).
    case invalid
    /// Already bound to another Tiler command — can be reassigned.
    case command(TilerCommand)
    /// Reserved by macOS (e.g. Mission Control, Spotlight). Never overwritten.
    case system(String)

    public var isBlocking: Bool {
        switch self {
        case .none, .command: false
        case .invalid, .system: true
        }
    }
}

public struct ShortcutConflictDetector: Sendable {
    /// System-reserved chords mapped to a description of what uses them.
    public let systemReserved: [KeyCombo: String]

    public init(systemReserved: [KeyCombo: String] = [:]) {
        self.systemReserved = systemReserved
    }

    public func conflict(
        for combo: KeyCombo,
        assigningTo command: TilerCommand,
        in bindings: [ShortcutBinding]
    ) -> ShortcutConflict {
        guard combo.isValidGlobalShortcut else { return .invalid }
        if let owner = systemReserved[combo] {
            return .system(owner)
        }
        if let existing = bindings.first(where: { $0.combo == combo && $0.command != command }) {
            return .command(existing.command)
        }
        return .none
    }

    /// Binds `combo` to `command`, clearing it from any other command. Returns nil if
    /// the conflict is blocking.
    public func reassigning(
        _ combo: KeyCombo,
        to command: TilerCommand,
        in bindings: [ShortcutBinding]
    ) -> [ShortcutBinding]? {
        guard !conflict(for: combo, assigningTo: command, in: bindings).isBlocking else { return nil }
        let others = bindings.filter { $0.command != command && $0.combo != combo }
        return others + [ShortcutBinding(command: command, combo: combo)]
    }

    /// Every chord bound more than once (e.g. after importing a hand-edited file).
    public static func duplicates(in bindings: [ShortcutBinding]) -> [KeyCombo: [TilerCommand]] {
        Dictionary(grouping: bindings, by: \.combo)
            .filter { $0.value.count > 1 }
            .mapValues { $0.map(\.command) }
    }
}
