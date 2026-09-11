import AppKit

/// Tiler is a menu bar utility, so it is driven by AppKit's lifecycle directly: the
/// status item, popover and windows are created by `AppEnvironment`, with SwiftUI views
/// inside them.
@main
enum TilerApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
