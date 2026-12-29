#if !APP_STORE
import ApplicationServices
import CoreGraphics
import TilerKit

/// Applies frames through Accessibility.
@MainActor
enum WindowMover {
    enum Outcome: Equatable {
        case moved(CGRect)
        case failed(AXError)
    }

    /// A second write often makes the size stick.
    static let retriesSize = true

    /// Size → position → size: the first size lets a window that is larger than the
    /// destination display fit before it moves; the second corrects apps that clamp size
    /// to the display they were on. `AXEnhancedUserInterface` (turned on by some apps and
    /// by VoiceOver) makes AX writes animate and drop, so it is switched off briefly.
    static func setFrame(_ frame: CGRect, of window: WindowRef, resizable: Bool) -> Outcome {
        let app = AXUIElementCreateApplication(window.pid)
        let enhanced = AX.bool(app, "AXEnhancedUserInterface") ?? false
        if enhanced { AX.set(app, "AXEnhancedUserInterface", kCFBooleanFalse) }
        defer { if enhanced { AX.set(app, "AXEnhancedUserInterface", kCFBooleanTrue) } }

        if resizable { AX.setSize(window.element, frame.size) }
        let status = AX.setPosition(window.element, frame.origin)
        if resizable { AX.setSize(window.element, frame.size) }
        guard status == .success else {
            Log.window.error("Position write failed: \(status.rawValue)")
            return .failed(status)
        }
        return .moved(AX.frame(window.element) ?? frame)
    }

    static func setPosition(_ origin: CGPoint, of window: WindowRef) -> Outcome {
        let status = AX.setPosition(window.element, origin)
        return status == .success ? .moved(AX.frame(window.element) ?? .zero) : .failed(status)
    }
}
#endif
