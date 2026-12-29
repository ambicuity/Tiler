import Foundation
import Observation
import SwiftUI
import TilerKit

/// Owns the persistent configuration. All changes go through `update(_:)`, which takes a
/// pure transform and produces a new value, notifies the app, and schedules a debounced
/// atomic save.
@MainActor
@Observable
final class SettingsStore {
    static let saveDelay: Duration = .milliseconds(400)

    private(set) var configuration: TilerConfiguration
    /// Set when the saved file could not be read and defaults were used instead.
    let loadProblem: String?
    /// Set while changes aren't reaching the disk; cleared by the next successful save.
    private(set) var saveProblem: String?

    @ObservationIgnored var onChange: ((_ old: TilerConfiguration, _ new: TilerConfiguration) -> Void)?
    /// False when an unreadable settings file is still in place and must not be overwritten.
    @ObservationIgnored private let canSave: Bool
    @ObservationIgnored private let store: ConfigurationStore
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    init(store: ConfigurationStore) {
        self.store = store
        let outcome = ConfigurationLoader.load(from: store)
        configuration = outcome.configuration
        loadProblem = outcome.problem
        canSave = outcome.canSave
        // When saving is blocked this records the problem instead of writing.
        if outcome.isNew { persist() }
    }

    // MARK: - Reading

    var activeProfile: Profile { configuration.activeProfile }
    var behavior: BehaviorSettings { configuration.activeProfile.behavior }
    var appearance: AppearanceSettings { configuration.appearance }
    var layouts: [Layout] { configuration.layouts }

    // MARK: - Writing

    func update(_ transform: (TilerConfiguration) -> TilerConfiguration) {
        let old = configuration
        let new = transform(old)
        guard new != old else { return }
        configuration = new
        onChange?(old, new)
        scheduleSave()
    }

    func updateProfile(_ transform: (Profile) -> Profile) {
        update { $0.updatingActiveProfile(transform) }
    }

    func updateBehavior(_ transform: (BehaviorSettings) -> BehaviorSettings) {
        updateProfile { profile in
            var copy = profile
            copy.behavior = transform(profile.behavior)
            return copy
        }
    }

    func updateLayout(_ id: UUID, _ transform: (Layout) -> Layout) {
        update { config in
            var copy = config
            guard let index = copy.layouts.firstIndex(where: { $0.id == id }) else { return config }
            copy.layouts[index] = transform(copy.layouts[index])
            return copy
        }
    }

    func replace(with configuration: TilerConfiguration) {
        update { _ in configuration.validated() }
    }

    func saveNow() {
        pendingSave?.cancel()
        persist()
    }

    // MARK: - Bindings

    func binding<Value>(_ keyPath: WritableKeyPath<TilerConfiguration, Value>) -> Binding<Value> {
        Binding(
            get: { self.configuration[keyPath: keyPath] },
            set: { value in
                self.update { config in
                    var copy = config
                    copy[keyPath: keyPath] = value
                    return copy
                }
            }
        )
    }

    func behaviorBinding<Value>(_ keyPath: WritableKeyPath<BehaviorSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.behavior[keyPath: keyPath] },
            set: { value in
                self.updateBehavior { behavior in
                    var copy = behavior
                    copy[keyPath: keyPath] = value
                    return copy
                }
            }
        )
    }

    func appearanceBinding<Value>(_ keyPath: WritableKeyPath<AppearanceSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.appearance[keyPath: keyPath] },
            set: { value in
                self.update { config in
                    var copy = config
                    copy.appearance[keyPath: keyPath] = value
                    return copy
                }
            }
        )
    }

    // MARK: - Private

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            self?.persist()
        }
    }

    private func persist() {
        guard canSave else {
            saveProblem = loadProblem
            return
        }
        do {
            try store.save(configuration)
            if saveProblem != nil { saveProblem = nil }
        } catch {
            Log.persistence.error("Save failed: \(String(describing: error), privacy: .public)")
            saveProblem = "Tiler couldn't save its settings: \(error.localizedDescription)"
        }
    }
}
