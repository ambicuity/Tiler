import OSLog

/// Unified-logging categories. Window titles are never logged; app identifiers are
/// logged with `.private` privacy unless diagnostics mode explicitly needs them.
public enum Log {
    public static let subsystem = "app.tiler.Tiler"

    public static let app = Logger(subsystem: subsystem, category: "Tiler.App")
    public static let window = Logger(subsystem: subsystem, category: "Tiler.Window")
    public static let snap = Logger(subsystem: subsystem, category: "Tiler.Snap")
    public static let layout = Logger(subsystem: subsystem, category: "Tiler.Layout")
    public static let display = Logger(subsystem: subsystem, category: "Tiler.Display")
    public static let accessibility = Logger(subsystem: subsystem, category: "Tiler.Accessibility")
    public static let shortcuts = Logger(subsystem: subsystem, category: "Tiler.Shortcuts")
    public static let persistence = Logger(subsystem: subsystem, category: "Tiler.Persistence")
}
