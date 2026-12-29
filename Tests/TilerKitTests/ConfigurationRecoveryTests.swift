import Foundation
import Testing
@testable import TilerKit

@Suite("Configuration recovery")
struct ConfigurationRecoveryTests {
    /// Encodes the default configuration, lets `edit` damage the JSON, and decodes it.
    private func decodeDefault(_ edit: (inout [String: Any]) -> Void) throws -> (original: TilerConfiguration, decoded: TilerConfiguration) {
        let original = TilerConfiguration.makeDefault()
        let object = try JSONSerialization.jsonObject(with: ConfigurationCoder.encode(original))
        var json = try #require(object as? [String: Any])
        edit(&json)
        return (original, try ConfigurationCoder.decode(JSONSerialization.data(withJSONObject: json)))
    }

    @Test("one unreadable layout doesn't discard the others")
    func unreadableLayout() throws {
        let (original, decoded) = try decodeDefault { json in
            var layouts = json["layouts"] as? [[String: Any]] ?? []
            layouts[0]["regions"] = "nonsense"
            json["layouts"] = layouts
        }
        #expect(decoded.layouts == Array(original.layouts.dropFirst()))
    }

    @Test("one unreadable shortcut doesn't reset the others")
    func unreadableShortcut() throws {
        let (original, decoded) = try decodeDefault { json in
            var profiles = json["profiles"] as? [[String: Any]] ?? []
            var shortcuts = profiles[0]["shortcuts"] as? [[String: Any]] ?? []
            shortcuts[0]["command"] = ["commandFromTheFuture": [String: Any]()]
            profiles[0]["shortcuts"] = shortcuts
            json["profiles"] = profiles
        }
        #expect(decoded.activeProfile.shortcuts == Array(original.activeProfile.shortcuts.dropFirst()))
    }

    @Test("out-of-range rectangles are brought back onto the display")
    func outOfRangeRectangles() {
        let wild = UnitRect(x: -4, y: 0, width: 1e300, height: 0)
        var config = TilerConfiguration.makeDefault()
        config.layouts[0].regions[0].unitRect = wild
        config.profiles[0].appRules = [AppRule(bundleIdentifier: "a.b", appName: "A", action: .custom(wild))]
        let valid = config.validated()
        #expect(valid.layouts[0].regions[0].unitRect.isWithinUnitSquare)
        #expect(valid.profiles[0].appRules[0].action == .custom(wild.clamped()))
        #expect(valid.layouts.dropFirst() == config.layouts.dropFirst())
    }

    private func withStore(_ contents: String, _ body: (FileConfigurationStore, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "TilerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = FileConfigurationStore(directory: directory)
        try Data(contents.utf8).write(to: store.fileURL)
        try body(store, directory)
    }

    @Test("unusable files are kept before defaults can overwrite them", arguments: [#"{"schemaVersion": 99}"#, "not json"])
    func keepsUnusableFile(contents: String) throws {
        try withStore(contents) { store, directory in
            let outcome = ConfigurationLoader.load(from: store)
            #expect(outcome.canSave)
            #expect(outcome.problem != nil)
            try store.save(outcome.configuration)
            let backups = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.contains("unreadable") }
            #expect(backups.count == 1)
            #expect(try backups.first.map { try String(contentsOf: $0, encoding: .utf8) } == contents)
        }
    }

    @Test("saving is refused when the unusable file can't be moved aside")
    func refusesToOverwrite() throws {
        try withStore("not json") { store, directory in
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
            let outcome = ConfigurationLoader.load(from: store)
            #expect(!outcome.canSave)
            #expect(outcome.problem != nil)
        }
    }

    @Test("a partly readable file is copied before its skipped entries are lost")
    func keepsPartlyReadableFile() throws {
        let contents = #"{"schemaVersion": 1, "layouts": [{"name": "Broken"}]}"#
        try withStore(contents) { store, directory in
            let outcome = ConfigurationLoader.load(from: store)
            #expect(outcome.canSave)
            #expect(outcome.problem != nil)
            #expect(!outcome.isNew)
            let copies = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.contains("unreadable") }
            #expect(try copies.map { try String(contentsOf: $0, encoding: .utf8) } == [contents])
        }
    }

    @Test("unrelated JSON is not mistaken for an old configuration")
    func unrelatedJSON() {
        #expect(throws: ConfigurationError.notAConfiguration) {
            try ConfigurationCoder.decode(Data(#"{"name": "some-package", "version": "2.0"}"#.utf8))
        }
    }

    @Test("a missing file is a normal first launch")
    func firstLaunch() {
        let outcome = ConfigurationLoader.load(from: InMemoryConfigurationStore())
        #expect(outcome.canSave)
        #expect(outcome.problem == nil)
    }
}
