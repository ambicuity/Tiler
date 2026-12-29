import Foundation
import Synchronization

public enum ConfigurationError: Error, Equatable, LocalizedError {
    case newerSchema(Int)
    case unsupportedSchema(Int)
    case notAConfiguration

    public var errorDescription: String? {
        switch self {
        case let .newerSchema(version):
            "This configuration was made by a newer version of Tiler (format \(version)). Update Tiler to open it."
        case let .unsupportedSchema(version):
            "This configuration uses an unsupported format (\(version))."
        case .notAConfiguration:
            "This file isn't a Tiler configuration."
        }
    }
}

public protocol ConfigurationStore: Sendable {
    /// Returns nil when nothing has been saved yet.
    func load() throws -> TilerConfiguration?
    func save(_ configuration: TilerConfiguration) throws
    /// Copies a file Tiler couldn't fully read before it is overwritten. Returns the
    /// copy's location, or nil when the store has no file.
    func backUpUnreadableFile() throws -> URL?
}

/// Encoding shared by the store, export and import.
public enum ConfigurationCoder {
    public static func encode(_ configuration: TilerConfiguration) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(configuration)
    }

    public static func decode(_ data: Data) throws -> TilerConfiguration {
        try ConfigurationMigrator.decode(data)
    }
}

/// Upgrades older on-disk formats to the current schema.
public enum ConfigurationMigrator {
    private struct VersionProbe: Decodable {
        let schemaVersion: Int?
    }

    /// Schema 0: written before profiles existed; settings lived at the top level.
    struct LegacyConfigurationV0: Decodable {
        var layouts: [Layout]?
        var appRules: [AppRule]?
        var shortcuts: [ShortcutBinding]?
        var behavior: BehaviorSettings?
        var appearance: AppearanceSettings?
        var hasCompletedOnboarding: Bool?

        /// Every field is optional, so any unrelated JSON object would decode.
        var isRecognizable: Bool {
            layouts != nil || appRules != nil || shortcuts != nil || behavior != nil || appearance != nil
        }
    }

    public static func decode(_ data: Data) throws -> TilerConfiguration {
        let decoder = JSONDecoder()
        let version = try decoder.decode(VersionProbe.self, from: data).schemaVersion ?? 0
        switch version {
        case TilerConfiguration.currentSchemaVersion:
            return try decoder.decode(TilerConfiguration.self, from: data).validated()
        case 0:
            let legacy = try decoder.decode(LegacyConfigurationV0.self, from: data)
            guard legacy.isRecognizable else { throw ConfigurationError.notAConfiguration }
            Log.persistence.notice("Migrating configuration from schema 0")
            return migrate(legacy)
        case let newer where newer > TilerConfiguration.currentSchemaVersion:
            throw ConfigurationError.newerSchema(newer)
        default:
            throw ConfigurationError.unsupportedSchema(version)
        }
    }

    static func migrate(_ legacy: LegacyConfigurationV0) -> TilerConfiguration {
        let profile = Profile(
            name: "Default",
            appRules: legacy.appRules ?? [],
            behavior: legacy.behavior ?? BehaviorSettings(),
            shortcuts: legacy.shortcuts ?? DefaultShortcuts.bindings()
        )
        return TilerConfiguration(
            layouts: legacy.layouts ?? LayoutPresets.makeDefaults(),
            profiles: [profile],
            activeProfileID: profile.id,
            appearance: legacy.appearance ?? AppearanceSettings(),
            hasCompletedOnboarding: legacy.hasCompletedOnboarding ?? false
        ).validated()
    }
}

/// `~/Library/Application Support/Tiler/configuration.json`, written atomically.
public struct FileConfigurationStore: ConfigurationStore {
    public let fileURL: URL

    public init(directory: URL) {
        self.fileURL = directory.appending(path: "configuration.json")
    }

    public static func applicationSupport() throws -> FileConfigurationStore {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return FileConfigurationStore(directory: base.appending(path: "Tiler", directoryHint: .isDirectory))
    }

    public func load() throws -> TilerConfiguration? {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return nil }
        let data = try Data(contentsOf: fileURL)
        return try ConfigurationCoder.decode(data)
    }

    public func save(_ configuration: TilerConfiguration) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try ConfigurationCoder.encode(configuration).write(to: fileURL, options: .atomic)
    }

    /// Keeps a copy so the user's data is never overwritten silently.
    @discardableResult
    public func backUpUnreadableFile() throws -> URL? {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backup = fileURL.deletingLastPathComponent().appending(path: "configuration-\(stamp).unreadable.json")
        try FileManager.default.copyItem(at: fileURL, to: backup)
        return backup
    }
}

/// For tests and SwiftUI previews only.
public final class InMemoryConfigurationStore: ConfigurationStore {
    private let storage: Mutex<TilerConfiguration?>

    public init(_ configuration: TilerConfiguration? = nil) {
        storage = Mutex(configuration)
    }

    public func load() throws -> TilerConfiguration? {
        storage.withLock { $0 }
    }

    public func save(_ configuration: TilerConfiguration) throws {
        storage.withLock { $0 = configuration }
    }

    public func backUpUnreadableFile() throws -> URL? { nil }
}
