#if APP_STORE
import AppKit
import Carbon
import TilerKit

/// Runs the companion "Tiler" shortcut in the background through Shortcuts Events.
///
/// The App Sandbox blocks the Accessibility API for other apps' windows, so in the Mac App
/// Store edition Apple's Shortcuts does the moving. The only thing sent is an app name, a
/// window number and a frame.
@MainActor
enum ShortcutsBridge {
    enum Setup: Equatable {
        case ready
        /// The user hasn't been asked yet, or Shortcuts Events couldn't be started.
        case needsConsent
        /// The user said no; only System Settings can change it now.
        case consentDenied
        case needsShortcut
    }

    enum RunResult: Equatable {
        case succeeded
        /// The user took the permission away, or the shortcut is gone.
        case setupLost
        case failed
    }

    static let shortcutName = "Tiler"
    static let eventsBundleID = "com.apple.shortcuts.events"
    static let automationSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!
    private static let timeoutSeconds: TimeInterval = 4
    private static var isWarm = false
    private static let launchTimeout: Duration = .seconds(3)
    private static let launchPollInterval: Duration = .milliseconds(100)

    /// `ask` shows macOS's consent alert if the user hasn't answered it yet. The check can
    /// wait for that answer, so it runs off the main thread.
    static func checkSetup(ask: Bool) async -> Setup {
        guard await startShortcutsEvents() else { return .needsConsent }
        switch await automationStatus(ask: ask) {
        case noErr:
            guard hasShortcut() else { return .needsShortcut }
            warmUp()
            return .ready
        case OSStatus(errAEEventNotPermitted): return .consentDenied
        default: return .needsConsent
        }
    }

    static func hasShortcut() -> Bool {
        let event = makeEvent(class: AEEventClass(kAECoreSuite), id: AEEventID(kAEDoObjectsExist))
        return send(event).reply?.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.booleanValue == true
    }

    static func move(_ request: ShortcutMoveRequest) -> RunResult {
        guard let event = makeRunEvent(request) else { return .failed }
        switch send(event).code {
        case noErr: return .succeeded
        case OSStatus(errAEEventNotPermitted), OSStatus(errAENoSuchObject): return .setupLost
        default: return .failed
        }
    }

    /// The first run after Shortcuts Events starts takes seconds, later ones a quarter of a
    /// second. This run matches no app, so it moves nothing, and nobody waits for it.
    private static func warmUp() {
        guard !isWarm else { return }
        isWarm = true
        let request = ShortcutMoveRequest(appName: "Tiler warm-up", index: 1, frame: CGRect(x: 0, y: 0, width: 500, height: 400))
        guard let event = makeRunEvent(request) else { return }
        _ = try? event.sendEvent(options: .noReply, timeout: 1)
    }

    /// Opens the bundled shortcut, so the Shortcuts app offers to add it.
    static func offerShortcut() -> Bool {
        guard let url = Bundle.main.url(forResource: shortcutName, withExtension: "shortcut") else {
            Log.app.fault("The companion shortcut is missing from the app")
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    // MARK: - Private

    private static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: eventsBundleID).isEmpty
    }

    private static func startShortcutsEvents() async -> Bool {
        if isRunning { return true }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: eventsBundleID) else { return false }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        } catch {
            Log.app.error("Shortcuts Events didn't start: \(error.localizedDescription, privacy: .public)")
            return false
        }
        let deadline = ContinuousClock.now + launchTimeout
        while !isRunning, ContinuousClock.now < deadline {
            try? await Task.sleep(for: launchPollInterval)
        }
        return isRunning
    }

    private nonisolated static func automationStatus(ask: Bool) async -> OSStatus {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.shortcuts.events")
                guard let address = target.aeDesc else {
                    continuation.resume(returning: OSStatus(procNotFound))
                    return
                }
                let status = AEDeterminePermissionToAutomateTarget(address, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask)
                continuation.resume(returning: status)
            }
        }
    }

    /// `run` in the Shortcuts scripting suite, with its `with input` parameter.
    private static func makeRunEvent(_ request: ShortcutMoveRequest) -> NSAppleEventDescriptor? {
        guard let json = try? request.json() else { return nil }
        let event = makeEvent(class: fourCharCode("srct"), id: fourCharCode("run "))
        event.setParam(NSAppleEventDescriptor(string: json), forKeyword: fourCharCode("inpt"))
        return event
    }

    /// An event whose target is `shortcut "Tiler"`.
    private static func makeEvent(class eventClass: AEEventClass, id: AEEventID) -> NSAppleEventDescriptor {
        let specifier = NSAppleEventDescriptor.record()
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: fourCharCode("srct")), forKeyword: AEKeyword(keyAEDesiredClass))
        specifier.setDescriptor(.null(), forKeyword: AEKeyword(keyAEContainer))
        specifier.setDescriptor(NSAppleEventDescriptor(enumCode: OSType(formName)), forKeyword: AEKeyword(keyAEKeyForm))
        specifier.setDescriptor(NSAppleEventDescriptor(string: shortcutName), forKeyword: AEKeyword(keyAEKeyData))
        let event = NSAppleEventDescriptor(
            eventClass: eventClass, eventID: id,
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: eventsBundleID),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        if let object = specifier.coerce(toDescriptorType: DescType(typeObjectSpecifier)) {
            event.setParam(object, forKeyword: AEKeyword(keyDirectObject))
        }
        return event
    }

    private static func send(_ event: NSAppleEventDescriptor) -> (reply: NSAppleEventDescriptor?, code: OSStatus) {
        do {
            let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: timeoutSeconds)
            let code = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? 0
            guard code == 0 else {
                Log.window.error("Shortcuts Events replied with error \(code)")
                return (nil, code)
            }
            return (reply, noErr)
        } catch {
            let code = (error as NSError).code
            Log.window.error("Shortcuts Events error \(code)")
            return (nil, OSStatus(truncatingIfNeeded: code))
        }
    }

    private static func fourCharCode(_ text: StaticString) -> OSType {
        text.withUTF8Buffer { $0.reduce(0) { $0 << 8 | OSType($1) } }
    }
}
#endif
