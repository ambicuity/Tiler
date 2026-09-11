import Foundation

public enum CommandCategory: String, CaseIterable, Sendable, Identifiable {
    case halves, quarters, thirds, sixths, size, position, displays, layouts, tiler

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .halves: "Halves & Center"
        case .quarters: "Quarters"
        case .thirds: "Thirds"
        case .sixths: "Sixths"
        case .size: "Size & Restore"
        case .position: "Position"
        case .displays: "Displays"
        case .layouts: "Layouts"
        case .tiler: "Tiler"
        }
    }
}

/// Display metadata for a command, from one table shared by every surface.
public struct CommandInfo: Sendable {
    public let command: TilerCommand
    public let title: String
    public let category: CommandCategory
    public let symbol: String
    /// Region drawn in the mini-display glyph, when the command has a spatial meaning.
    public let glyph: UnitRect?
    public let keywords: [String]
}

public enum CommandCatalog {
    /// Window and app commands in the order the Shortcuts page lists them.
    public static let standardCommands: [TilerCommand] = {
        let regions: [SnapRegion] = [
            .leftHalf, .rightHalf, .topHalf, .bottomHalf, .centerHalf,
            .topLeft, .topRight, .bottomLeft, .bottomRight,
            .leftThird, .centerThird, .rightThird, .leftTwoThirds, .centerTwoThirds, .rightTwoThirds,
            .topLeftSixth, .topCenterSixth, .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth,
        ]
        return regions.map(TilerCommand.snap) + [
            .snap(.maximize), .snap(.almostMaximize), .center, .makeLarger, .makeSmaller, .restore, .undo,
            .moveToEdge(.left), .moveToEdge(.right), .moveToEdge(.up), .moveToEdge(.down),
            .moveToDisplay(.next), .moveToDisplay(.previous),
            .moveToDisplay(.left), .moveToDisplay(.right), .moveToDisplay(.up), .moveToDisplay(.down),
            .nextLayout, .previousLayout,
            .snapMode, .commandPalette, .togglePause, .openMenu, .openSettings,
        ]
    }()

    public static func info(for command: TilerCommand, layoutName: String? = nil) -> CommandInfo {
        switch command {
        case let .snap(region):
            return CommandInfo(
                command: command, title: region.title, category: category(for: region),
                symbol: symbol(for: region), glyph: region.unitRect, keywords: ["snap", "tile"]
            )
        case .center:
            return make(command, "Center", .halves, "rectangle.center.inset.filled", UnitRect(x: 0.25, y: 0.2, width: 0.5, height: 0.6), ["middle"])
        case .makeLarger:
            return make(command, "Make Larger", .size, "arrow.up.left.and.arrow.down.right", UnitRect(x: 0.12, y: 0.12, width: 0.76, height: 0.76), ["grow", "bigger"])
        case .makeSmaller:
            return make(command, "Make Smaller", .size, "arrow.down.right.and.arrow.up.left", UnitRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4), ["shrink"])
        case .restore:
            return make(command, "Restore", .size, "arrow.uturn.backward", UnitRect(x: 0.2, y: 0.18, width: 0.6, height: 0.64), ["original", "reset"])
        case .undo:
            return make(command, "Undo Last Tiling", .size, "arrow.uturn.backward", nil, ["revert"])
        case let .moveToEdge(direction):
            let glyph: UnitRect = switch direction {
            case .left: UnitRect(x: 0, y: 0.25, width: 0.45, height: 0.5)
            case .right: UnitRect(x: 0.55, y: 0.25, width: 0.45, height: 0.5)
            case .up: UnitRect(x: 0.27, y: 0, width: 0.46, height: 0.45)
            case .down: UnitRect(x: 0.27, y: 0.55, width: 0.46, height: 0.45)
            }
            let symbol = switch direction {
            case .left: "arrow.left.to.line"
            case .right: "arrow.right.to.line"
            case .up: "arrow.up.to.line"
            case .down: "arrow.down.to.line"
            }
            return make(command, "Move to \(direction.title) Edge", .position, symbol, glyph, ["push", "align"])
        case let .moveToDisplay(move):
            let symbol = switch move {
            case .next, .right: "arrow.right"
            case .previous, .left: "arrow.left"
            case .up: "arrow.up"
            case .down: "arrow.down"
            }
            return make(command, move.title, .displays, symbol, nil, ["monitor", "screen", "move"])
        case .applyLayout:
            return make(command, layoutName ?? "Layout", .layouts, "rectangle.split.2x1", nil, ["layout", "arrange"])
        case .nextLayout:
            return make(command, "Next Layout", .layouts, "arrow.right", nil, ["cycle"])
        case .previousLayout:
            return make(command, "Previous Layout", .layouts, "arrow.left", nil, ["cycle"])
        case .snapMode:
            return make(command, "Snap Mode", .tiler, "rectangle.dashed", nil, ["keyboard", "zones"])
        case .commandPalette:
            return make(command, "Command Palette", .tiler, "magnifyingglass", nil, ["search", "find"])
        case .togglePause:
            return make(command, "Pause or Resume Tiler", .tiler, "pause.circle", nil, ["disable", "stop"])
        case .openMenu:
            return make(command, "Open Tiler Menu", .tiler, "menubar.rectangle", nil, ["menu", "popover"])
        case .openSettings:
            return make(command, "Open Settings", .tiler, "gearshape", nil, ["preferences"])
        }
    }

    public static func category(for region: SnapRegion) -> CommandCategory {
        switch region {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf, .centerHalf: .halves
        case .topLeft, .topRight, .bottomLeft, .bottomRight: .quarters
        case .leftThird, .centerThird, .rightThird, .leftTwoThirds, .centerTwoThirds, .rightTwoThirds: .thirds
        case .topLeftSixth, .topCenterSixth, .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth: .sixths
        case .maximize, .almostMaximize: .size
        }
    }

    public static func symbol(for region: SnapRegion) -> String {
        switch region {
        case .leftHalf: "rectangle.lefthalf.inset.filled"
        case .rightHalf: "rectangle.righthalf.inset.filled"
        case .topHalf: "rectangle.tophalf.inset.filled"
        case .bottomHalf: "rectangle.bottomhalf.inset.filled"
        case .centerHalf: "rectangle.center.inset.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .leftThird, .leftTwoThirds: "rectangle.leftthird.inset.filled"
        case .centerThird, .centerTwoThirds: "rectangle.center.inset.filled"
        case .rightThird, .rightTwoThirds: "rectangle.rightthird.inset.filled"
        case .topLeftSixth, .topCenterSixth, .topRightSixth,
             .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth: "rectangle.split.3x1"
        case .maximize: "rectangle.inset.filled"
        case .almostMaximize: "rectangle.center.inset.filled"
        }
    }

    private static func make(
        _ command: TilerCommand, _ title: String, _ category: CommandCategory,
        _ symbol: String, _ glyph: UnitRect?, _ keywords: [String]
    ) -> CommandInfo {
        CommandInfo(command: command, title: title, category: category, symbol: symbol, glyph: glyph, keywords: keywords)
    }
}
