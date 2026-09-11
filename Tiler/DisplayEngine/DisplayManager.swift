import AppKit
import Observation
import TilerKit

/// Builds the canonical display model from `NSScreen` and keeps it current.
///
/// Rebuilds only when macOS reports a screen-parameter change (debounced), then reports
/// which displays were added or removed. Saved layouts are never modified here.
@MainActor
@Observable
final class DisplayManager {
    private(set) var graph = DisplayGraph(displays: [])
    private(set) var converter = CoordinateConverter(primaryDisplayHeight: 0)

    @ObservationIgnored var onChange: ((_ added: [DisplayDescriptor], _ removed: [DisplayDescriptor]) -> Void)?
    @ObservationIgnored private var token: NSObjectProtocol?
    @ObservationIgnored private var pendingRebuild: Task<Void, Never>?

    init() {
        rebuild(notify: false)
        token = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRebuild() }
        }
    }

    var displays: [DisplayDescriptor] { graph.displays }

    var displayUnderCursor: DisplayDescriptor? {
        graph.display(containing: converter.canonicalPoint(fromCocoa: NSEvent.mouseLocation))
    }

    func screen(for display: DisplayDescriptor) -> NSScreen? {
        NSScreen.screens.first { Self.displayID(of: $0) == display.id }
    }

    func cocoaRect(_ canonical: CGRect) -> CGRect {
        converter.cocoaRect(fromCanonical: canonical)
    }

    /// Re-reads the displays now (commands call this so the usable area reflects the
    /// current Dock size and visibility). Cheap: a handful of `NSScreen` reads.
    func refresh() {
        pendingRebuild?.cancel()
        rebuild(notify: true)
    }

    private func scheduleRebuild() {
        pendingRebuild?.cancel()
        pendingRebuild = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.rebuild(notify: true)
        }
    }

    private func rebuild(notify: Bool) {
        let old = graph.displays
        let screens = NSScreen.screens
        guard let primary = screens.first else {
            graph = DisplayGraph(displays: [])
            Log.display.notice("No displays available")
            if notify { onChange?([], old) }
            return
        }
        let converter = CoordinateConverter(primaryDisplayHeight: primary.frame.maxY)
        self.converter = converter
        let displays = screens.compactMap { screen -> DisplayDescriptor? in
            guard let id = Self.displayID(of: screen) else { return nil }
            return DisplayDescriptor(
                id: id,
                uuid: Self.uuid(for: id),
                name: screen.localizedName,
                frame: converter.canonicalRect(fromCocoa: screen.frame),
                visibleFrame: converter.canonicalRect(fromCocoa: screen.visibleFrame),
                scale: screen.backingScaleFactor,
                rotation: CGDisplayRotation(id),
                isMain: screen == primary
            )
        }
        graph = DisplayGraph(displays: displays)
        Log.display.info("Display model rebuilt: \(displays.count) display(s)")
        guard notify else { return }
        let oldIDs = Set(old.map(\.uuid)), newIDs = Set(displays.map(\.uuid))
        let added = displays.filter { !oldIDs.contains($0.uuid) }
        let removed = old.filter { !newIDs.contains($0.uuid) }
        if !added.isEmpty || !removed.isEmpty || old != displays {
            onChange?(added, removed)
        }
    }

    static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    static func uuid(for id: CGDirectDisplayID) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "display-\(id)" }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
