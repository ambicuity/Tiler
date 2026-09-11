/// A command bound to a key chord.
public struct ShortcutBinding: Codable, Hashable, Sendable, Identifiable {
    public var command: TilerCommand
    public var combo: KeyCombo

    public init(command: TilerCommand, combo: KeyCombo) {
        self.command = command
        self.combo = combo
    }

    public var id: String { command.id }
}

/// Defaults chosen to avoid common conflicts: everything sits behind ⌃⌥ (or ⌃⌥⌘ for
/// display moves), which macOS and most apps leave free. ⌘-only chords like ⌘Z or ⌘K
/// are never used globally because they would break every app.
public enum DefaultShortcuts {
    public static func bindings() -> [ShortcutBinding] {
        let co: ModifierSet = [.control, .option]
        let coc: ModifierSet = [.control, .option, .command]
        let cos: ModifierSet = [.control, .option, .shift]
        func bind(_ command: TilerCommand, _ key: UInt32, _ modifiers: ModifierSet) -> ShortcutBinding {
            ShortcutBinding(command: command, combo: KeyCombo(keyCode: key, modifiers: modifiers))
        }
        return [
            bind(.snap(.leftHalf), KeyCodes.leftArrow, co),
            bind(.snap(.rightHalf), KeyCodes.rightArrow, co),
            bind(.snap(.topHalf), KeyCodes.upArrow, co),
            bind(.snap(.bottomHalf), KeyCodes.downArrow, co),
            bind(.snap(.topLeft), KeyCodes.u, co),
            bind(.snap(.topRight), KeyCodes.i, co),
            bind(.snap(.bottomLeft), KeyCodes.j, co),
            bind(.snap(.bottomRight), KeyCodes.k, co),
            bind(.snap(.leftThird), KeyCodes.d, co),
            bind(.snap(.centerThird), KeyCodes.f, co),
            bind(.snap(.rightThird), KeyCodes.g, co),
            bind(.snap(.leftTwoThirds), KeyCodes.e, co),
            bind(.snap(.rightTwoThirds), KeyCodes.t, co),
            bind(.snap(.maximize), KeyCodes.returnKey, co),
            bind(.snap(.almostMaximize), KeyCodes.upArrow, cos),
            bind(.center, KeyCodes.c, co),
            bind(.makeLarger, KeyCodes.equal, co),
            bind(.makeSmaller, KeyCodes.minus, co),
            bind(.restore, KeyCodes.delete, co),
            bind(.undo, KeyCodes.z, co),
            bind(.moveToDisplay(.next), KeyCodes.rightArrow, coc),
            bind(.moveToDisplay(.previous), KeyCodes.leftArrow, coc),
            bind(.nextLayout, KeyCodes.rightBracket, co),
            bind(.previousLayout, KeyCodes.leftBracket, co),
            bind(.snapMode, KeyCodes.space, co),
            bind(.commandPalette, KeyCodes.slash, co),
            bind(.togglePause, KeyCodes.p, co),
        ]
    }
}
