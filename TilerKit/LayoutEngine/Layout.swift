import Foundation

/// Optional window-title matching for layouts and app rules.
public struct TitleMatch: Codable, Hashable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable {
        case contains, prefix, exact

        public var title: String {
            switch self {
            case .contains: "Contains"
            case .prefix: "Starts With"
            case .exact: "Is Exactly"
            }
        }
    }

    public var mode: Mode
    public var pattern: String

    public init(mode: Mode = .contains, pattern: String) {
        self.mode = mode
        self.pattern = pattern
    }

    /// Case- and diacritic-insensitive. An empty pattern matches everything.
    public func matches(_ title: String?) -> Bool {
        let needle = pattern.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return true }
        guard let title else { return false }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        switch mode {
        case .contains:
            return title.range(of: needle, options: options) != nil
        case .prefix:
            return title.range(of: needle, options: options.union(.anchored)) != nil
        case .exact:
            return title.compare(needle, options: options) == .orderedSame
        }
    }
}

/// Which application window a layout region is reserved for.
public struct WindowAssignment: Codable, Hashable, Sendable {
    public var bundleIdentifier: String
    public var appName: String
    public var titleMatch: TitleMatch?
    /// Launch the app when the layout is applied and it is not running.
    public var launchIfNeeded: Bool
    public var minimumWidth: Double?
    public var minimumHeight: Double?

    public init(
        bundleIdentifier: String,
        appName: String,
        titleMatch: TitleMatch? = nil,
        launchIfNeeded: Bool = false,
        minimumWidth: Double? = nil,
        minimumHeight: Double? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.titleMatch = titleMatch
        self.launchIfNeeded = launchIfNeeded
        self.minimumWidth = minimumWidth
        self.minimumHeight = minimumHeight
    }
}

/// One rectangle of a layout. Doubles as a snap zone in Snap Mode.
public struct LayoutRegion: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var unitRect: UnitRect
    public var assignment: WindowAssignment?
    /// Overrides the layout's display for this region (e.g. docs on the secondary display).
    public var display: DisplayTarget?

    public init(
        id: UUID = UUID(),
        name: String,
        unitRect: UnitRect,
        assignment: WindowAssignment? = nil,
        display: DisplayTarget? = nil
    ) {
        self.id = id
        self.name = name
        self.unitRect = unitRect
        self.assignment = assignment
        self.display = display
    }

    public var displayName: String {
        assignment?.appName ?? name
    }
}

/// A saved arrangement of regions, optionally bound to specific applications.
public struct Layout: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var display: DisplayTarget
    public var regions: [LayoutRegion]
    public var isFavorite: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        symbol: String = "rectangle.split.2x1",
        display: DisplayTarget = .active,
        regions: [LayoutRegion],
        isFavorite: Bool = false
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.display = display
        self.regions = regions
        self.isFavorite = isFavorite
    }

    public var assignedApps: [WindowAssignment] {
        regions.compactMap(\.assignment)
    }

    public var summary: String {
        let count = regions.count
        let regionText = count == 1 ? "1 region" : "\(count) regions"
        let apps = assignedApps.map(\.appName)
        return apps.isEmpty ? regionText : "\(regionText) · \(apps.joined(separator: ", "))"
    }

    /// A copy with fresh identifiers, used by Duplicate.
    public func duplicated(name newName: String) -> Layout {
        Layout(
            name: newName,
            symbol: symbol,
            display: display,
            regions: regions.map { LayoutRegion(name: $0.name, unitRect: $0.unitRect, assignment: $0.assignment, display: $0.display) },
            isFavorite: false
        )
    }
}
