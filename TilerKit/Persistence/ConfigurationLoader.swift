import Foundation

/// Reads the saved configuration at launch without ever putting the user's file at risk.
public enum ConfigurationLoader {
    public struct Outcome: Sendable {
        public let configuration: TilerConfiguration
        /// Shown to the user when some or all of the saved settings couldn't be used.
        public let problem: String?
        /// False when the only copy of a file Tiler couldn't fully read is still in place:
        /// saving would destroy it.
        public let canSave: Bool
        /// True when these are defaults that aren't on disk yet.
        public let isNew: Bool
    }

    public static func load(from store: ConfigurationStore) -> Outcome {
        do {
            let (saved, issues) = try DecodingIssues.counting { try store.load() }
            guard let saved else {
                return Outcome(configuration: .makeDefault(), problem: nil, canSave: true, isNew: true)
            }
            guard issues > 0 else {
                return Outcome(configuration: saved, problem: nil, canSave: true, isNew: false)
            }
            return preservingFile(
                in: store, configuration: saved, isNew: false,
                reason: "Some saved settings couldn't be read and were skipped."
            )
        } catch {
            Log.persistence.error("Configuration unreadable: \(String(describing: error), privacy: .public)")
            let reason = (error as? ConfigurationError)?.errorDescription ?? "Tiler couldn't read its settings."
            var hint = ""
            if case .newerSchema = error as? ConfigurationError {
                hint = " After updating, import it from Settings › About."
            }
            return preservingFile(
                in: store, configuration: .makeDefault(), isNew: true,
                reason: "\(reason) Tiler started fresh.", hint: hint
            )
        }
    }

    /// Allows saving only once a copy of the original file is safe.
    private static func preservingFile(
        in store: ConfigurationStore, configuration: TilerConfiguration, isNew: Bool, reason: String, hint: String = ""
    ) -> Outcome {
        do {
            let kept = try store.backUpUnreadableFile().map { " The old file was kept as \($0.lastPathComponent).\(hint)" } ?? ""
            return Outcome(configuration: configuration, problem: reason + kept, canSave: true, isNew: isNew)
        } catch {
            Log.persistence.error("Backup failed: \(String(describing: error), privacy: .public)")
            return Outcome(
                configuration: configuration,
                problem: "\(reason) The old file couldn't be backed up, so changes won't be saved. Move the file elsewhere, then reopen Tiler.",
                canSave: false,
                isNew: isNew
            )
        }
    }
}
