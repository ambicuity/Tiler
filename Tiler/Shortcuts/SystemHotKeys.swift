import AppKit
import Carbon.HIToolbox
import TilerKit

/// Shortcuts reserved by macOS (Mission Control, Spotlight, input sources, screenshots…),
/// read with `CopySymbolicHotKeys`. Tiler refuses to take these rather than silently
/// overriding them.
enum SystemHotKeys {
    static let owner = "macOS (System Settings › Keyboard › Keyboard Shortcuts)"

    static func reserved() -> [KeyCombo: String] {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
              let entries = unmanaged?.takeRetainedValue() as? [[String: Any]]
        else { return [:] }
        var result: [KeyCombo: String] = [:]
        for entry in entries {
            guard (entry["kHISymbolicHotKeyEnabled"] as? Bool) ?? false,
                  let code = entry["kHISymbolicHotKeyCode"] as? Int,
                  let rawModifiers = entry["kHISymbolicHotKeyModifiers"] as? Int,
                  code >= 0, code < 0xFFFF
            else { continue }
            result[KeyCombo(keyCode: UInt32(code), modifiers: modifiers(from: rawModifiers))] = owner
        }
        return result
    }

    /// Entries use either Carbon (`cmdKey`…) or NSEvent-style flags depending on source.
    static func modifiers(from raw: Int) -> ModifierSet {
        var set: ModifierSet = []
        if raw & 0xFFFF_0000 != 0 {
            let flags = NSEvent.ModifierFlags(rawValue: UInt(raw))
            if flags.contains(.command) { set.insert(.command) }
            if flags.contains(.option) { set.insert(.option) }
            if flags.contains(.control) { set.insert(.control) }
            if flags.contains(.shift) { set.insert(.shift) }
        } else {
            if raw & cmdKey != 0 { set.insert(.command) }
            if raw & optionKey != 0 { set.insert(.option) }
            if raw & controlKey != 0 { set.insert(.control) }
            if raw & shiftKey != 0 { set.insert(.shift) }
        }
        return set
    }
}

extension ModifierSet {
    init(_ flags: NSEvent.ModifierFlags) {
        var set: ModifierSet = []
        if flags.contains(.command) { set.insert(.command) }
        if flags.contains(.option) { set.insert(.option) }
        if flags.contains(.control) { set.insert(.control) }
        if flags.contains(.shift) { set.insert(.shift) }
        self = set
    }
}
