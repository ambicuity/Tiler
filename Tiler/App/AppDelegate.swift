import AppKit
import TilerKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var environment: AppEnvironment?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let arguments = ProcessInfo.processInfo.arguments
        let environment = AppEnvironment(store: Self.makeStore(arguments: arguments))
        self.environment = environment
        environment.start()
        if arguments.contains("--open-settings") {
            environment.openSettings(nil)
        }
    }

    /// `--ui-testing` runs against an in-memory configuration so tests never touch the
    /// user's settings file; `--skip-onboarding` starts past the first-run flow.
    private static func makeStore(arguments: [String]) -> ConfigurationStore {
        if arguments.contains("--ui-testing") {
            var configuration = TilerConfiguration.makeDefault()
            configuration.hasCompletedOnboarding = arguments.contains("--skip-onboarding")
            if arguments.contains("--no-smart-snap") {
                // End-to-end runs need deterministic drag results regardless of the
                // user's other windows.
                configuration = configuration.updatingActiveProfile { profile in
                    var copy = profile
                    copy.behavior.snap.smartSnapEnabled = false
                    return copy
                }
            }
            if let index = arguments.firstIndex(of: "--ignore-bundle"), arguments.indices.contains(index + 1) {
                let bundle = arguments[index + 1]
                configuration = configuration.updatingActiveProfile { profile in
                    var copy = profile
                    copy.behavior = profile.behavior.settingApp(bundle, ignored: true)
                    return copy
                }
            }
            return InMemoryConfigurationStore(configuration)
        }
        do {
            return try FileConfigurationStore.applicationSupport()
        } catch {
            // Without Application Support Tiler still works; changes just won't persist.
            Log.persistence.fault("Application Support unavailable: \(String(describing: error), privacy: .public)")
            return InMemoryConfigurationStore()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        environment?.shutdown()
    }

    /// Opening Tiler again (Finder, Spotlight) shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        environment?.openSettings(nil)
        return false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
}
