import AppKit
import Observation
import SwiftUI
import TilerKit

/// Keyboard-driven zone picker over the target window's display: number keys pick a
/// zone, arrows move the selection, ⏎ places, ⇥ cycles zone sets, Esc exits.
@MainActor
@Observable
final class SnapModeModel {
    var display: DisplayDescriptor?
    var sets: [Layout] = []
    var setIndex = 0
    var selected = 0
    var appName = ""
    var gap: Double = 0
    var margin: Double = 0

    var currentSet: Layout? { sets.indices.contains(setIndex) ? sets[setIndex] : nil }
    var regions: [LayoutRegion] { currentSet?.regions ?? [] }

    /// Canonical frame of a zone.
    func frame(for index: Int) -> CGRect? {
        guard let display, regions.indices.contains(index) else { return nil }
        return WindowGeometry.frame(for: regions[index].unitRect, in: display.visibleFrame, gap: gap, margin: margin)
    }

    func cycleSet(by offset: Int) {
        guard !sets.isEmpty else { return }
        setIndex = (setIndex + offset + sets.count) % sets.count
        selected = 0
    }

    func move(_ direction: Direction) {
        guard let origin = frame(for: selected) else { return }
        let center = CGPoint(x: origin.midX, y: origin.midY)
        let best = regions.indices
            .filter { $0 != selected }
            .compactMap { index -> (Int, Double)? in
                guard let f = frame(for: index) else { return nil }
                let dx = f.midX - center.x, dy = f.midY - center.y
                let inDirection = switch direction {
                case .left: dx < -1
                case .right: dx > 1
                case .up: dy < -1
                case .down: dy > 1
                }
                return inDirection ? (index, dx * dx + dy * dy) : nil
            }
            .min { $0.1 < $1.1 }
        if let best { selected = best.0 }
    }
}

@MainActor
final class SnapModeController {
    private unowned let environment: AppEnvironment
    private let model = SnapModeModel()
    private var panel: FloatingPanel?
    private var monitor: Any?
    private var target: WindowRef?
    private var isClosing = false

    private static let digitCodes: [UInt32] = [
        KeyCodes.one, KeyCodes.two, KeyCodes.three, KeyCodes.four, KeyCodes.five,
        KeyCodes.six, KeyCodes.seven, KeyCodes.eight, KeyCodes.nine,
    ]

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func show(target: WindowRef) {
        let (classification, snapshot) = environment.windows.classify(target, explicit: true)
        guard case .manageable = classification, let frame = snapshot.frame,
              let display = environment.displays.graph.display(for: frame)
        else {
            if case let .ignored(reason) = classification {
                environment.notices.toast(reason.message, symbol: "macwindow")
            }
            return
        }
        self.target = target
        let config = environment.settings.configuration
        // The layout in use comes first, then the built-in sets, then favorites.
        let current = environment.runtime.currentLayoutID.flatMap(config.layout(withID:))
        var sets = LayoutPresets.snapModeSets() + config.favoriteLayouts.filter { $0.id != current?.id }
        if let current {
            sets.insert(current, at: 0)
        }
        model.display = display
        model.sets = sets
        model.setIndex = 0
        model.selected = 0
        model.appName = target.appName
        model.gap = config.activeProfile.behavior.windowGap
        model.margin = config.activeProfile.behavior.edgeMargin

        let panel = self.panel ?? FloatingPanel(contentRect: .zero)
        self.panel = panel
        panel.onCancel = { [weak self] in self?.close(commit: nil) }
        panel.onResignKey = { [weak self] in self?.close(commit: nil) }
        panel.contentView = NSHostingView(rootView: SnapModeView(
            model: model,
            commit: { [weak self] index in self?.close(commit: index) },
            cancel: { [weak self] in self?.close(commit: nil) }
        ))
        panel.setFrame(environment.displays.cocoaRect(display.frame), display: true)
        isClosing = false
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let code = UInt32(event.keyCode)
            let shift = event.modifierFlags.contains(.shift)
            let handled = MainActor.assumeIsolated { self?.handleKey(code, shift: shift) ?? false }
            return handled ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// Returns true when the key was handled.
    private func handleKey(_ code: UInt32, shift: Bool) -> Bool {
        if let digit = Self.digitCodes.firstIndex(of: code) {
            if digit < model.regions.count { close(commit: digit) }
            return true
        }
        switch code {
        case KeyCodes.leftArrow: model.move(.left)
        case KeyCodes.rightArrow: model.move(.right)
        case KeyCodes.upArrow: model.move(.up)
        case KeyCodes.downArrow: model.move(.down)
        case KeyCodes.tab: model.cycleSet(by: shift ? -1 : 1)
        case KeyCodes.returnKey, 76: close(commit: model.selected)
        case KeyCodes.escape: close(commit: nil)
        default: return false
        }
        return true
    }

    private func close(commit index: Int?) {
        guard !isClosing else { return }
        isClosing = true
        removeKeyMonitor()
        panel?.orderOut(nil)
        guard let target else { return }
        target.application?.activate()
        if let index, let frame = model.frame(for: index), let display = model.display {
            let zone = model.regions[index].unitRect
            environment.executor.place(target, at: frame, on: display, explicit: true, context: PlacementContext(zone: zone))
        }
        self.target = nil
    }
}
