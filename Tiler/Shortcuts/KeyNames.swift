import Carbon.HIToolbox
import TilerKit

/// Key labels for the user's current keyboard layout (so ⌃⌥U shows the right character
/// on AZERTY, Dvorak…). Arrows, F-keys and specials use fixed symbols.
enum KeyNames {
    private static let layoutIndependent: Set<UInt32> = [
        KeyCodes.returnKey, KeyCodes.tab, KeyCodes.space, KeyCodes.delete, KeyCodes.escape,
        KeyCodes.forwardDelete, KeyCodes.leftArrow, KeyCodes.rightArrow, KeyCodes.upArrow,
        KeyCodes.downArrow, KeyCodes.home, KeyCodes.end, KeyCodes.pageUp, KeyCodes.pageDown,
    ]

    static func name(_ keyCode: UInt32) -> String {
        if layoutIndependent.contains(keyCode) || KeyCodes.isFunctionKey(keyCode) {
            return KeyCodes.name(keyCode)
        }
        return translated(keyCode)?.uppercased() ?? KeyCodes.name(keyCode)
    }

    private static func translated(_ keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return nil }
        return bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout -> String? in
            var deadKeyState: UInt32 = 0
            var characters = [UniChar](repeating: 0, count: 4)
            var length = 0
            let status = UCKeyTranslate(
                layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeyState, characters.count, &length, &characters
            )
            guard status == noErr, length > 0 else { return nil }
            let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
    }
}
