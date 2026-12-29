import Foundation
import Testing
@testable import TilerKit

@Suite("Persistence")
struct PersistenceTests {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "TilerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("default configuration is valid and useful")
    func defaults() {
        let config = TilerConfiguration.makeDefault()
        #expect(config.layouts.count >= 8)
        #expect(config.profiles.count == 1)
        #expect(config.activeProfile.id == config.activeProfileID)
        #expect(!config.hasCompletedOnboarding)
        #expect(ShortcutConflictDetector.duplicates(in: config.activeProfile.shortcuts).isEmpty)
        #expect(config.activeProfile.shortcuts.contains { if case .applyLayout = $0.command { true } else { false } })
    }

    @Test("round-trips through JSON")
    func roundTrip() throws {
        var config = TilerConfiguration.makeDefault()
        config.appearance.previewStyle = .outline
        config = config.updatingActiveProfile { profile in
            var p = profile
            p.appRules = [AppRule(bundleIdentifier: "com.apple.Safari", appName: "Safari", titleMatch: TitleMatch(mode: .prefix, pattern: "Docs"), action: .custom(UnitRect(x: 0.1, y: 0, width: 0.5, height: 1)), display: .specific(uuid: "U", name: "Studio"))]
            p.behavior.windowGap = 14
            return p
        }
        let decoded = try ConfigurationCoder.decode(ConfigurationCoder.encode(config))
        #expect(decoded == config)
    }

    @Test("file store saves atomically and loads")
    func fileStore() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileConfigurationStore(directory: directory)
        #expect(try store.load() == nil)
        let config = TilerConfiguration.makeDefault()
        try store.save(config)
        #expect(try store.load() == config)
    }

    @Test("missing keys fall back to defaults instead of failing")
    func missingKeys() throws {
        let json = #"{"schemaVersion": 1, "profiles": [{"id": "6E2D0C2E-4B1C-4E43-9E7B-0B7A1A9E2F10", "name": "Work", "behavior": {"windowGap": 20}}], "activeProfileID": "6E2D0C2E-4B1C-4E43-9E7B-0B7A1A9E2F10"}"#
        let config = try ConfigurationCoder.decode(Data(json.utf8))
        #expect(config.activeProfile.name == "Work")
        #expect(config.activeProfile.behavior.windowGap == 20)
        #expect(config.activeProfile.behavior.dragToSnapEnabled)
        #expect(!config.activeProfile.shortcuts.isEmpty)
        #expect(!config.layouts.isEmpty)
    }

    @Test("invalid values are clamped or defaulted")
    func invalidValues() throws {
        let json = #"{"schemaVersion": 1, "profiles": [{"id": "6E2D0C2E-4B1C-4E43-9E7B-0B7A1A9E2F10", "behavior": {"windowGap": 900, "edgeMargin": "wide"}}], "activeProfileID": "6E2D0C2E-4B1C-4E43-9E7B-0B7A1A9E2F10"}"#
        let behavior = try ConfigurationCoder.decode(Data(json.utf8)).activeProfile.behavior
        #expect(behavior.windowGap == BehaviorSettings.gapRange.upperBound)
        #expect(behavior.edgeMargin == BehaviorSettings().edgeMargin)
    }

    @Test("migrates schema 0 (pre-profiles) into a Default profile")
    func migration() throws {
        let rule = AppRule(bundleIdentifier: "com.apple.Terminal", appName: "Terminal", action: .snap(.bottomRight))
        let legacy: [String: Any] = [
            "appRules": [try JSONSerialization.jsonObject(with: JSONEncoder().encode(rule))],
            "behavior": ["windowGap": 4],
            "hasCompletedOnboarding": true,
        ]
        let data = try JSONSerialization.data(withJSONObject: legacy)
        let config = try ConfigurationCoder.decode(data)
        #expect(config.schemaVersion == TilerConfiguration.currentSchemaVersion)
        #expect(config.profiles.count == 1)
        #expect(config.activeProfile.appRules == [rule])
        #expect(config.activeProfile.behavior.windowGap == 4)
        #expect(config.hasCompletedOnboarding)
        #expect(!config.layouts.isEmpty)
    }

    @Test("refuses files from a newer version")
    func newer() {
        #expect(throws: ConfigurationError.newerSchema(99)) {
            try ConfigurationCoder.decode(Data(#"{"schemaVersion": 99}"#.utf8))
        }
    }

    @Test("validation repairs dangling references")
    func validation() {
        var config = TilerConfiguration.makeDefault()
        let removed = config.layouts.removeFirst()
        config.activeProfileID = UUID()
        config.profiles[0].defaultLayoutID = removed.id
        let valid = config.validated()
        #expect(valid.activeProfileID == valid.profiles[0].id)
        #expect(valid.profiles[0].defaultLayoutID == nil)
        #expect(!valid.profiles[0].shortcuts.contains { $0.command == .applyLayout(removed.id) })

        var empty = config
        empty.profiles = []
        #expect(empty.validated().profiles.count == 1)
    }

    @Test("backup keeps a copy of unreadable files")
    func backup() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileConfigurationStore(directory: directory)
        try Data("not json".utf8).write(to: store.fileURL)
        #expect(throws: (any Error).self) { try store.load() }
        let backup = try #require(try store.backUpUnreadableFile())
        #expect(FileManager.default.fileExists(atPath: backup.path(percentEncoded: false)))
        #expect(try Data(contentsOf: backup) == Data("not json".utf8))
    }

    @Test("in-memory store for previews")
    func inMemory() throws {
        let store = InMemoryConfigurationStore()
        #expect(try store.load() == nil)
        try store.save(.makeDefault())
        #expect(try store.load() != nil)
    }
}
