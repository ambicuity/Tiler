/// Snapping and window-placement preferences. Stored per profile.
public struct BehaviorSettings: Codable, Hashable, Sendable {
    public static let gapRange: ClosedRange<Double> = 0...40
    public static let marginRange: ClosedRange<Double> = 0...60
    public static let previewDelayRange: ClosedRange<Double> = 0...0.6

    public var dragToSnapEnabled: Bool
    public var snap: SnapConfiguration
    public var showSnapPreview: Bool
    /// Seconds the cursor must dwell in a zone before the preview appears.
    public var previewDelay: Double
    public var windowGap: Double
    public var edgeMargin: Double
    public var appRulesEnabled: Bool
    public var wrapAroundDisplays: Bool
    public var restoreWindowsOnDisplayReconnect: Bool
    /// Displays where Tiler does nothing (by persistent UUID).
    public var excludedDisplayUUIDs: [String]
    /// Apps for which Tiler steps aside entirely while they are frontmost: no window
    /// shortcuts, no drag-to-snap, no rules (Pause and the palette keep working).
    public var ignoredBundleIDs: [String]
    /// Dragging a snapped window away restores the size it had before snapping.
    public var restoreSizeOnUnsnap: Bool
    /// Pressing the same half shortcut again cycles ½ → ⅔ → ⅓.
    public var cycleSizesOnRepeat: Bool

    public init(
        dragToSnapEnabled: Bool = true,
        snap: SnapConfiguration = SnapConfiguration(),
        showSnapPreview: Bool = true,
        previewDelay: Double = 0.12,
        windowGap: Double = 8,
        edgeMargin: Double = 8,
        appRulesEnabled: Bool = true,
        wrapAroundDisplays: Bool = true,
        restoreWindowsOnDisplayReconnect: Bool = true,
        excludedDisplayUUIDs: [String] = [],
        ignoredBundleIDs: [String] = [],
        restoreSizeOnUnsnap: Bool = true,
        cycleSizesOnRepeat: Bool = true
    ) {
        self.dragToSnapEnabled = dragToSnapEnabled
        self.snap = snap
        self.showSnapPreview = showSnapPreview
        self.previewDelay = previewDelay
        self.windowGap = windowGap
        self.edgeMargin = edgeMargin
        self.appRulesEnabled = appRulesEnabled
        self.wrapAroundDisplays = wrapAroundDisplays
        self.restoreWindowsOnDisplayReconnect = restoreWindowsOnDisplayReconnect
        self.excludedDisplayUUIDs = excludedDisplayUUIDs
        self.ignoredBundleIDs = ignoredBundleIDs
        self.restoreSizeOnUnsnap = restoreSizeOnUnsnap
        self.cycleSizesOnRepeat = cycleSizesOnRepeat
    }

    public func isDisplayExcluded(_ uuid: String) -> Bool {
        excludedDisplayUUIDs.contains(uuid)
    }

    public func settingDisplay(_ uuid: String, excluded: Bool) -> BehaviorSettings {
        var copy = self
        copy.excludedDisplayUUIDs = excluded
            ? Array(Set(excludedDisplayUUIDs).union([uuid])).sorted()
            : excludedDisplayUUIDs.filter { $0 != uuid }
        return copy
    }

    public func isIgnored(_ bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return ignoredBundleIDs.contains(bundleIdentifier)
    }

    public func settingApp(_ bundleIdentifier: String, ignored: Bool) -> BehaviorSettings {
        var copy = self
        copy.ignoredBundleIDs = ignored
            ? Array(Set(ignoredBundleIDs).union([bundleIdentifier])).sorted()
            : ignoredBundleIDs.filter { $0 != bundleIdentifier }
        return copy
    }
}

extension BehaviorSettings {
    private enum CodingKeys: String, CodingKey {
        case dragToSnapEnabled, snap, showSnapPreview, previewDelay, windowGap, edgeMargin
        case appRulesEnabled, wrapAroundDisplays, restoreWindowsOnDisplayReconnect, excludedDisplayUUIDs
        case ignoredBundleIDs, restoreSizeOnUnsnap, cycleSizesOnRepeat
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BehaviorSettings()
        self.init(
            dragToSnapEnabled: c.value(.dragToSnapEnabled, default: d.dragToSnapEnabled),
            snap: c.value(.snap, default: d.snap),
            showSnapPreview: c.value(.showSnapPreview, default: d.showSnapPreview),
            previewDelay: c.value(.previewDelay, default: d.previewDelay).clamped(to: Self.previewDelayRange),
            windowGap: c.value(.windowGap, default: d.windowGap).clamped(to: Self.gapRange),
            edgeMargin: c.value(.edgeMargin, default: d.edgeMargin).clamped(to: Self.marginRange),
            appRulesEnabled: c.value(.appRulesEnabled, default: d.appRulesEnabled),
            wrapAroundDisplays: c.value(.wrapAroundDisplays, default: d.wrapAroundDisplays),
            restoreWindowsOnDisplayReconnect: c.value(.restoreWindowsOnDisplayReconnect, default: d.restoreWindowsOnDisplayReconnect),
            excludedDisplayUUIDs: c.value(.excludedDisplayUUIDs, default: d.excludedDisplayUUIDs),
            ignoredBundleIDs: c.value(.ignoredBundleIDs, default: d.ignoredBundleIDs),
            restoreSizeOnUnsnap: c.value(.restoreSizeOnUnsnap, default: d.restoreSizeOnUnsnap),
            cycleSizesOnRepeat: c.value(.cycleSizesOnRepeat, default: d.cycleSizesOnRepeat)
        )
    }
}
