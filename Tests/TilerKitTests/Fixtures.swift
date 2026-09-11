import CoreGraphics
@testable import TilerKit

/// Display arrangements used across tests. Canonical coordinates (top-left origin).
enum Fixtures {
    /// 1512×982 laptop, menu bar 33pt, Dock 70pt at the bottom.
    static let laptop = DisplayDescriptor(
        id: 1, uuid: "LAPTOP", name: "Built-in",
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 879),
        scale: 2, isMain: true
    )

    /// 2560×1440 non-Retina display placed to the LEFT of the laptop (negative x),
    /// aligned to the laptop's top.
    static let leftExternal = DisplayDescriptor(
        id: 2, uuid: "LEFT", name: "Studio",
        frame: CGRect(x: -2560, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: -2560, y: 25, width: 2560, height: 1415),
        scale: 1
    )

    /// Portrait 1440×2560 display to the RIGHT of the laptop, raised above it
    /// (negative y).
    static let rightPortrait = DisplayDescriptor(
        id: 3, uuid: "PORTRAIT", name: "Portrait",
        frame: CGRect(x: 1512, y: -800, width: 1440, height: 2560),
        visibleFrame: CGRect(x: 1512, y: -775, width: 1440, height: 2535),
        scale: 2, rotation: 90
    )

    /// Display stacked ABOVE the laptop.
    static let above = DisplayDescriptor(
        id: 4, uuid: "ABOVE", name: "Above",
        frame: CGRect(x: 0, y: -1080, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: -1055, width: 1920, height: 1055),
        scale: 1
    )

    static let threeDisplays = DisplayGraph(displays: [laptop, leftExternal, rightPortrait])
}
