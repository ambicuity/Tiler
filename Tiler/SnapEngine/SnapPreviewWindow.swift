import AppKit
import TilerKit

/// The translucent target shown while dragging a window toward a zone.
///
/// A borderless, non-activating, click-through panel hosting `NSGlassEffectView` with a
/// faint accent tint. It is ordered directly *below* the dragged window so it never
/// covers it. With Reduce Transparency (or the Outline style) it becomes an opaque-edged
/// outline; with Reduce Motion it appears and moves without animation.
@MainActor
final class SnapPreviewWindow {
    static let cornerRadius: CGFloat = 18

    private let panel: NSPanel
    private let glass = NSGlassEffectView()
    private let outline = NSView()
    private let label = NSTextField(labelWithString: "")
    private(set) var isVisible = false
    private var lastAnnouncement: String?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.setAccessibilityElement(false)

        let container = NSView()
        panel.contentView = container

        outline.wantsLayer = true
        outline.layer?.cornerRadius = Self.cornerRadius
        outline.layer?.cornerCurve = .continuous
        outline.autoresizingMask = [.width, .height]

        glass.cornerRadius = Self.cornerRadius
        glass.autoresizingMask = [.width, .height]

        label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        label.textColor = .labelColor
        label.setAccessibilityElement(false)

        container.addSubview(outline)
        container.addSubview(glass)
        container.addSubview(label)
    }

    /// - Parameters:
    ///   - frame: target frame in **Cocoa** coordinates.
    ///   - windowNumber: the dragged window, so the preview can sit just below it.
    func show(
        frame: CGRect,
        title: String,
        detail: String?,
        appearance: AppearanceSettings,
        below windowNumber: CGWindowID?
    ) {
        let workspace = NSWorkspace.shared
        let reduceMotion = workspace.accessibilityDisplayShouldReduceMotion || appearance.motion != .native
        let useGlass = appearance.previewStyle == .glass && !workspace.accessibilityDisplayShouldReduceTransparency
        let accent = NSColor.controlAccentColor

        glass.isHidden = !useGlass
        glass.tintColor = accent.withAlphaComponent(0.22)
        outline.layer?.backgroundColor = accent.withAlphaComponent(useGlass ? 0 : 0.16).cgColor
        outline.layer?.borderColor = (useGlass ? NSColor.white.withAlphaComponent(0.5) : accent).cgColor
        outline.layer?.borderWidth = workspace.accessibilityDisplayShouldIncreaseContrast ? 3 : (useGlass ? 1 : 2)

        label.stringValue = detail.map { "\(title)  ·  \($0)" } ?? title
        label.isHidden = frame.width < 180 || frame.height < 80
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: 18, y: 16))

        if isVisible, !reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }

        if !isVisible {
            if let windowNumber {
                panel.level = .normal
                panel.order(.below, relativeTo: Int(windowNumber))
            } else {
                panel.level = .floating
                panel.orderFrontRegardless()
            }
            panel.alphaValue = reduceMotion ? 1 : 0
            if !reduceMotion {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.1
                    panel.animator().alphaValue = 1
                }
            }
            isVisible = true
        }
        announce(title)
    }

    /// Hides immediately — the preview must never linger once the cursor leaves a zone.
    func hide() {
        guard isVisible else { return }
        panel.orderOut(nil)
        isVisible = false
        lastAnnouncement = nil
    }

    private func announce(_ title: String) {
        guard title != lastAnnouncement else { return }
        lastAnnouncement = title
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: "Snap to \(title)", .priority: NSAccessibilityPriorityLevel.medium.rawValue]
        )
    }
}
