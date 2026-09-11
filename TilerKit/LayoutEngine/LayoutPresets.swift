import Foundation

/// Built-in layouts. They are copied into the user's configuration on first launch, so
/// every preset is fully editable.
public enum LayoutPresets {
    public static func makeDefaults() -> [Layout] {
        [
            twoColumns(), mainSidebar(), threeColumns(), fourGrid(), focus(),
            developer(), research(), presentation(), goldenThirds(), pillar(),
        ]
    }

    public static func twoColumns() -> Layout {
        Layout(name: "Two Columns", symbol: "rectangle.split.2x1", regions: [
            region("Left", 0, 0, 0.5, 1),
            region("Right", 0.5, 0, 0.5, 1),
        ], isFavorite: true)
    }

    public static func mainSidebar() -> Layout {
        Layout(name: "Main + Sidebar", symbol: "rectangle.righthalf.inset.filled", regions: [
            region("Main", 0, 0, 0.7, 1),
            region("Sidebar", 0.7, 0, 0.3, 1),
        ])
    }

    public static func threeColumns() -> Layout {
        Layout(name: "Three Columns", symbol: "rectangle.split.3x1", regions: [
            region("Left", 0, 0, 0.33, 1),
            region("Center", 0.33, 0, 0.34, 1),
            region("Right", 0.67, 0, 0.33, 1),
        ], isFavorite: true)
    }

    public static func fourGrid() -> Layout {
        Layout(name: "Four Grid", symbol: "rectangle.split.2x2", regions: [
            region("Top Left", 0, 0, 0.5, 0.5),
            region("Top Right", 0.5, 0, 0.5, 0.5),
            region("Bottom Left", 0, 0.5, 0.5, 0.5),
            region("Bottom Right", 0.5, 0.5, 0.5, 0.5),
        ], isFavorite: true)
    }

    public static func focus() -> Layout {
        Layout(name: "Focus", symbol: "rectangle.center.inset.filled", regions: [
            region("Focus", 0.15, 0.06, 0.7, 0.88),
        ], isFavorite: true)
    }

    public static func developer() -> Layout {
        Layout(name: "Developer", symbol: "chevron.left.forwardslash.chevron.right", regions: [
            region("Editor", 0, 0, 0.6, 1, app: app("com.apple.dt.Xcode", "Xcode")),
            region("Terminal", 0.6, 0, 0.4, 0.5, app: app("com.apple.Terminal", "Terminal")),
            region("Browser", 0.6, 0.5, 0.4, 0.5, app: app("com.apple.Safari", "Safari")),
        ], isFavorite: true)
    }

    public static func research() -> Layout {
        Layout(name: "Research", symbol: "book", regions: [
            region("Browser", 0, 0, 0.5, 1, app: app("com.apple.Safari", "Safari")),
            region("Notes", 0.5, 0, 0.5, 0.5, app: app("com.apple.Notes", "Notes")),
            region("Reference", 0.5, 0.5, 0.5, 0.5, app: app("com.apple.Preview", "Preview")),
        ])
    }

    public static func presentation() -> Layout {
        Layout(name: "Presentation", symbol: "video", regions: [
            region("Presentation", 0, 0, 0.67, 1, app: app("com.apple.iWork.Keynote", "Keynote")),
            region("Notes", 0.67, 0, 0.33, 0.5, app: app("com.apple.Notes", "Notes")),
            region("Reference", 0.67, 0.5, 0.33, 0.5),
        ], isFavorite: true)
    }

    public static func goldenThirds() -> Layout {
        Layout(name: "Golden Thirds", symbol: "rectangle.split.2x1", regions: [
            region("Primary", 0, 0, 0.62, 1),
            region("Secondary", 0.62, 0, 0.38, 1),
        ])
    }

    public static func pillar() -> Layout {
        Layout(name: "Pillar", symbol: "rectangle.split.3x1", regions: [
            region("Left Rail", 0, 0, 0.22, 1),
            region("Pillar", 0.22, 0, 0.56, 1),
            region("Right Rail", 0.78, 0, 0.22, 1),
        ])
    }

    /// Built-in zone sets for Snap Mode. Each set tiles without overlaps so every zone is
    /// visible and clickable; ⇥ cycles between sets.
    public static func snapModeSets() -> [Layout] {
        let third = 1.0 / 3.0
        return [
            Layout(name: "Halves", symbol: "rectangle.split.2x1", regions: [
                region("Left Half", 0, 0, 0.5, 1),
                region("Right Half", 0.5, 0, 0.5, 1),
            ]),
            Layout(name: "Quarters", symbol: "rectangle.split.2x2", regions: [
                region("Top Left", 0, 0, 0.5, 0.5),
                region("Top Right", 0.5, 0, 0.5, 0.5),
                region("Bottom Left", 0, 0.5, 0.5, 0.5),
                region("Bottom Right", 0.5, 0.5, 0.5, 0.5),
            ]),
            Layout(name: "Thirds", symbol: "rectangle.split.3x1", regions: [
                region("Left Third", 0, 0, third, 1),
                region("Center Third", third, 0, third, 1),
                region("Right Third", 2 * third, 0, third, 1),
            ]),
        ]
    }

    // MARK: - Helpers

    private static func region(
        _ name: String,
        _ x: Double, _ y: Double, _ width: Double, _ height: Double,
        app: WindowAssignment? = nil
    ) -> LayoutRegion {
        LayoutRegion(name: name, unitRect: UnitRect(x: x, y: y, width: width, height: height), assignment: app)
    }

    private static func app(_ bundleIdentifier: String, _ name: String) -> WindowAssignment {
        WindowAssignment(bundleIdentifier: bundleIdentifier, appName: name)
    }
}
