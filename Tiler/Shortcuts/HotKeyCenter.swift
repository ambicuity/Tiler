import AppKit
import Carbon.HIToolbox
import Observation
import TilerKit

/// Global shortcuts through Carbon's `RegisterEventHotKey` — the supported API for
/// system-wide hotkeys. It needs no Accessibility permission and does not poll.
@MainActor
@Observable
final class HotKeyCenter {
    static let reregisterDelay: Duration = .milliseconds(100)

    /// Commands whose chord could not be registered (usually another app owns it).
    private(set) var failures: [TilerCommand: OSStatus] = [:]
    /// The shortcut recorder currently capturing keys. Only one at a time: starting a
    /// second recorder takes over (the first sees the owner change and stops).
    private(set) var recordingOwner: String?

    @ObservationIgnored var onCommand: ((TilerCommand) -> Void)?
    @ObservationIgnored private var handlerRef: EventHandlerRef?
    @ObservationIgnored private var registered: [UInt32: (ref: EventHotKeyRef, command: TilerCommand)] = [:]
    @ObservationIgnored private var bindings: [ShortcutBinding] = []
    @ObservationIgnored private var nextID: UInt32 = 1
    @ObservationIgnored private var isSessionActive = true
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []
    @ObservationIgnored private var reregisterTask: Task<Void, Never>?
    private static let signature: OSType = 0x5449_4C52 // "TILR"

    init() {
        installHandler()
        observeSystem()
    }

    /// Hotkeys are off while recording a shortcut or while the user session is inactive
    /// (fast user switching), so Carbon never consumes keys meant for something else.
    var isSuspended: Bool { recordingOwner != nil || !isSessionActive }

    func register(_ bindings: [ShortcutBinding]) {
        self.bindings = bindings
        guard !isSuspended else { return }
        registerCurrent()
    }

    func beginRecording(owner: String) {
        recordingOwner = owner
        unregisterAll()
    }

    func endRecording(owner: String) {
        guard recordingOwner == owner else { return }
        recordingOwner = nil
        reregister()
    }

    /// Registers the current bindings again — after the session returns, or after an app
    /// that owned one of our chords quits.
    func reregister() {
        guard !isSuspended else { return }
        registerCurrent()
    }

    /// Unregisters every hotkey and removes the Carbon event handler (on shutdown).
    func invalidate() {
        for token in tokens { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        tokens = []
        reregisterTask?.cancel()
        unregisterAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
        handlerRef = nil
    }

    func unregisterAll() {
        for entry in registered.values {
            UnregisterEventHotKey(entry.ref)
        }
        registered = [:]
    }

    private func registerCurrent() {
        unregisterAll()
        var newFailures: [TilerCommand: OSStatus] = [:]
        for binding in bindings {
            let id = nextID
            nextID &+= 1
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                binding.combo.keyCode,
                Self.carbonModifiers(binding.combo.modifiers),
                EventHotKeyID(signature: Self.signature, id: id),
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                registered[id] = (ref, binding.command)
            } else {
                newFailures[binding.command] = status
                Log.shortcuts.error("Hotkey registration failed (\(status)) for \(binding.command.id, privacy: .public)")
            }
        }
        failures = newFailures
    }

    private func observeSystem() {
        let center = NSWorkspace.shared.notificationCenter
        tokens = [
            center.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isSessionActive = false
                    self?.unregisterAll()
                }
            },
            center.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sessionBecameActive() }
            },
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.failures.isEmpty else { return }
                    self.reregister()
                }
            },
        ]
    }

    private func sessionBecameActive() {
        isSessionActive = true
        reregisterTask?.cancel()
        reregisterTask = Task { [weak self] in
            try? await Task.sleep(for: Self.reregisterDelay)
            guard !Task.isCancelled else { return }
            self?.reregister()
        }
    }

    private func installHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, refcon in
            guard let event, let refcon else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
            )
            guard status == noErr else { return status }
            let center = Unmanaged<HotKeyCenter>.fromOpaque(refcon).takeUnretainedValue()
            let id = hotKeyID.id
            MainActor.assumeIsolated { center.handle(id) }
            return noErr
        }, 1, &spec, refcon, &handlerRef)
        if status != noErr {
            Log.shortcuts.fault("Could not install hotkey handler: \(status)")
        }
    }

    private func handle(_ id: UInt32) {
        guard let command = registered[id]?.command else { return }
        onCommand?(command)
    }

    static func carbonModifiers(_ modifiers: ModifierSet) -> UInt32 {
        var result = 0
        if modifiers.contains(.command) { result |= cmdKey }
        if modifiers.contains(.option) { result |= optionKey }
        if modifiers.contains(.control) { result |= controlKey }
        if modifiers.contains(.shift) { result |= shiftKey }
        return UInt32(result)
    }
}
