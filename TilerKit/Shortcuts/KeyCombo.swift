/// Modifier keys, independent of AppKit/Carbon so the model stays testable.
public struct ModifierSet: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static let control = ModifierSet(rawValue: 1 << 0)
    public static let option = ModifierSet(rawValue: 1 << 1)
    public static let shift = ModifierSet(rawValue: 1 << 2)
    public static let command = ModifierSet(rawValue: 1 << 3)

    /// Apple's canonical order: ⌃ ⌥ ⇧ ⌘.
    public var symbols: [String] {
        var result: [String] = []
        if contains(.control) { result.append("⌃") }
        if contains(.option) { result.append("⌥") }
        if contains(.shift) { result.append("⇧") }
        if contains(.command) { result.append("⌘") }
        return result
    }

    public var spokenNames: [String] {
        var result: [String] = []
        if contains(.control) { result.append("Control") }
        if contains(.option) { result.append("Option") }
        if contains(.shift) { result.append("Shift") }
        if contains(.command) { result.append("Command") }
        return result
    }
}

/// A key chord: virtual key code (layout independent) + modifiers.
public struct KeyCombo: Codable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: ModifierSet

    public init(keyCode: UInt32, modifiers: ModifierSet) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Global shortcuts need ⌃, ⌥ or ⌘ (⇧ alone would break typing) unless it is an F-key.
    public var isValidGlobalShortcut: Bool {
        KeyCodes.isFunctionKey(keyCode) || !modifiers.intersection([.control, .option, .command]).isEmpty
    }

    /// Individual keycaps, e.g. ["⌃", "⌥", "←"].
    public func keycaps(keyName: (UInt32) -> String = KeyCodes.name) -> [String] {
        modifiers.symbols + [keyName(keyCode)]
    }

    public func displayString(keyName: (UInt32) -> String = KeyCodes.name) -> String {
        keycaps(keyName: keyName).joined()
    }

    /// For VoiceOver: "Control Option Left Arrow".
    public func spokenDescription(keyName: (UInt32) -> String = KeyCodes.spokenName) -> String {
        (modifiers.spokenNames + [keyName(keyCode)]).joined(separator: " ")
    }
}

/// Virtual key codes (kVK_*) and US-layout fallback names. The app replaces letter names
/// with the current keyboard layout's characters at runtime.
public enum KeyCodes {
    public static let a: UInt32 = 0, s: UInt32 = 1, d: UInt32 = 2, f: UInt32 = 3, h: UInt32 = 4
    public static let g: UInt32 = 5, z: UInt32 = 6, x: UInt32 = 7, c: UInt32 = 8, v: UInt32 = 9
    public static let b: UInt32 = 11, q: UInt32 = 12, w: UInt32 = 13, e: UInt32 = 14, r: UInt32 = 15
    public static let y: UInt32 = 16, t: UInt32 = 17, o: UInt32 = 31, u: UInt32 = 32, i: UInt32 = 34
    public static let p: UInt32 = 35, l: UInt32 = 37, j: UInt32 = 38, k: UInt32 = 40, n: UInt32 = 45, m: UInt32 = 46
    public static let one: UInt32 = 18, two: UInt32 = 19, three: UInt32 = 20, four: UInt32 = 21
    public static let five: UInt32 = 23, six: UInt32 = 22, seven: UInt32 = 26, eight: UInt32 = 28
    public static let nine: UInt32 = 25, zero: UInt32 = 29
    public static let equal: UInt32 = 24, minus: UInt32 = 27
    public static let rightBracket: UInt32 = 30, leftBracket: UInt32 = 33
    public static let quote: UInt32 = 39, semicolon: UInt32 = 41, backslash: UInt32 = 42
    public static let comma: UInt32 = 43, slash: UInt32 = 44, period: UInt32 = 47, grave: UInt32 = 50
    public static let returnKey: UInt32 = 36, tab: UInt32 = 48, space: UInt32 = 49
    public static let delete: UInt32 = 51, escape: UInt32 = 53, forwardDelete: UInt32 = 117
    public static let leftArrow: UInt32 = 123, rightArrow: UInt32 = 124
    public static let downArrow: UInt32 = 125, upArrow: UInt32 = 126
    public static let home: UInt32 = 115, end: UInt32 = 119, pageUp: UInt32 = 116, pageDown: UInt32 = 121

    public static let functionKeys: [UInt32: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    public static func isFunctionKey(_ code: UInt32) -> Bool {
        functionKeys[code] != nil
    }

    private static let names: [UInt32: String] = [
        a: "A", s: "S", d: "D", f: "F", h: "H", g: "G", z: "Z", x: "X", c: "C", v: "V",
        b: "B", q: "Q", w: "W", e: "E", r: "R", y: "Y", t: "T", o: "O", u: "U", i: "I",
        p: "P", l: "L", j: "J", k: "K", n: "N", m: "M",
        one: "1", two: "2", three: "3", four: "4", five: "5", six: "6", seven: "7",
        eight: "8", nine: "9", zero: "0", equal: "=", minus: "-",
        rightBracket: "]", leftBracket: "[", quote: "'", semicolon: ";", backslash: "\\",
        comma: ",", slash: "/", period: ".", grave: "`",
        returnKey: "↩", tab: "⇥", space: "Space", delete: "⌫", escape: "⎋", forwardDelete: "⌦",
        leftArrow: "←", rightArrow: "→", downArrow: "↓", upArrow: "↑",
        home: "↖", end: "↘", pageUp: "⇞", pageDown: "⇟",
    ]

    private static let spokenNames: [UInt32: String] = [
        returnKey: "Return", tab: "Tab", space: "Space", delete: "Delete", escape: "Escape",
        forwardDelete: "Forward Delete", leftArrow: "Left Arrow", rightArrow: "Right Arrow",
        downArrow: "Down Arrow", upArrow: "Up Arrow", equal: "Equals", minus: "Minus",
        leftBracket: "Left Bracket", rightBracket: "Right Bracket", slash: "Slash",
        comma: "Comma", period: "Period", home: "Home", end: "End", pageUp: "Page Up", pageDown: "Page Down",
    ]

    public static func name(_ code: UInt32) -> String {
        names[code] ?? functionKeys[code] ?? "Key \(code)"
    }

    public static func spokenName(_ code: UInt32) -> String {
        spokenNames[code] ?? name(code)
    }
}
