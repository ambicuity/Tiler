/// Apps Tiler needs to know about by bundle identifier.
public enum KnownApps {
    /// Apps that implement their own window dragging; drag-to-snap would fight them, so
    /// Tiler never snaps their drags (shortcuts still work). List informed by Rectangle's.
    public static let dragSnapIncompatible: Set<String> = [
        "com.install4j",
        "com.mathworks.matlab",
        "com.live2d.cubism.CECubismEditorApp",
        "com.aquafold.datastudio.DataStudio",
        "com.adobe.illustrator",
        "com.adobe.AfterEffects",
    ]

    /// Other window managers that also react to shortcuts or drags.
    public static let otherWindowManagers: [String: String] = [
        "com.knollsoft.Rectangle": "Rectangle",
        "com.knollsoft.Hookshot": "Hookshot",
        "com.crowdcafe.windowmagnet": "Magnet",
        "com.hegenberg.BetterSnapTool": "BetterSnapTool",
        "com.manytricks.Moom": "Moom",
        "com.divisiblebyzero.Spectacle": "Spectacle",
        "com.mizage.Divvy": "Divvy",
        "com.MrKai77.Loop": "Loop",
    ]

    /// True when drags in this app should never snap. Also matches bundle-id prefixes
    /// (install4j apps share a vendor prefix).
    public static func refusesDragSnap(_ bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return dragSnapIncompatible.contains { bundleIdentifier == $0 || bundleIdentifier.hasPrefix($0 + ".") }
    }
}
