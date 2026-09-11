import Foundation
import Testing
@testable import TilerKit

@Suite("Shortcuts")
struct ShortcutTests {
    let leftHalf = KeyCombo(keyCode: KeyCodes.leftArrow, modifiers: [.control, .option])

    @Test("display strings use Apple's modifier order")
    func display() {
        let combo = KeyCombo(keyCode: KeyCodes.r, modifiers: [.command, .shift, .option, .control])
        #expect(combo.displayString() == "⌃⌥⇧⌘R")
        #expect(leftHalf.keycaps() == ["⌃", "⌥", "←"])
        #expect(leftHalf.spokenDescription() == "Control Option Left Arrow")
    }

    @Test("global shortcuts need a real modifier unless they are F-keys")
    func validity() {
        #expect(!KeyCombo(keyCode: KeyCodes.a, modifiers: []).isValidGlobalShortcut)
        #expect(!KeyCombo(keyCode: KeyCodes.a, modifiers: [.shift]).isValidGlobalShortcut)
        #expect(KeyCombo(keyCode: 122, modifiers: []).isValidGlobalShortcut)
        #expect(leftHalf.isValidGlobalShortcut)
    }

    @Test("default shortcuts contain no duplicates and are all valid")
    func defaults() {
        let bindings = DefaultShortcuts.bindings()
        #expect(ShortcutConflictDetector.duplicates(in: bindings).isEmpty)
        let allValid = bindings.allSatisfy { $0.combo.isValidGlobalShortcut }
        #expect(allValid)
        #expect(Set(bindings.map(\.command)).count == bindings.count)
    }

    @Test("detects internal, system and invalid conflicts")
    func conflicts() {
        let system = KeyCombo(keyCode: KeyCodes.space, modifiers: [.command])
        let detector = ShortcutConflictDetector(systemReserved: [system: "Spotlight"])
        let bindings = DefaultShortcuts.bindings()
        #expect(detector.conflict(for: leftHalf, assigningTo: .snap(.leftHalf), in: bindings) == .none)
        #expect(detector.conflict(for: leftHalf, assigningTo: .center, in: bindings) == .command(.snap(.leftHalf)))
        #expect(detector.conflict(for: system, assigningTo: .center, in: bindings) == .system("Spotlight"))
        #expect(detector.conflict(for: KeyCombo(keyCode: KeyCodes.a, modifiers: []), assigningTo: .center, in: bindings) == .invalid)
    }

    @Test("reassigning clears the previous owner; system chords are refused")
    func reassign() throws {
        let system = KeyCombo(keyCode: KeyCodes.space, modifiers: [.command])
        let detector = ShortcutConflictDetector(systemReserved: [system: "Spotlight"])
        let bindings = DefaultShortcuts.bindings()
        let updated = try #require(detector.reassigning(leftHalf, to: .center, in: bindings))
        #expect(updated.first { $0.command == .center }?.combo == leftHalf)
        #expect(!updated.contains { $0.command == .snap(.leftHalf) })
        #expect(ShortcutConflictDetector.duplicates(in: updated).isEmpty)
        #expect(detector.reassigning(system, to: .center, in: bindings) == nil)
    }

    @Test("profile shortcut edits return copies")
    func profileCopies() {
        let profile = Profile(name: "Work")
        let changed = profile.settingShortcut(nil, for: .snap(.leftHalf))
        #expect(profile.combo(for: .snap(.leftHalf)) == leftHalf)
        #expect(changed.combo(for: .snap(.leftHalf)) == nil)
    }
}

@Suite("Commands")
struct CommandTests {
    @Test("every standard command has catalog info and a unique id")
    func catalog() {
        let commands = CommandCatalog.standardCommands
        #expect(Set(commands.map(\.id)).count == commands.count)
        for command in commands {
            #expect(!CommandCatalog.info(for: command).title.isEmpty)
        }
    }

    @Test("commands survive a Codable round trip")
    func codable() throws {
        let commands: [TilerCommand] = [.snap(.topLeft), .moveToDisplay(.next), .moveToEdge(.up), .applyLayout(.init())]
        let data = try JSONEncoder().encode(commands)
        #expect(try JSONDecoder().decode([TilerCommand].self, from: data) == commands)
    }
}

@Suite("FuzzyMatcher")
struct FuzzyMatcherTests {
    let titles = ["Left Half", "Left Two Thirds", "Bottom Left", "Maximize", "Next Display", "Developer"]

    private func ranked(_ query: String) -> [String] {
        FuzzyMatcher.rank(titles, query: query) { ($0, []) }
    }

    @Test("prefix beats word prefix beats subsequence")
    func ranking() {
        #expect(ranked("left").prefix(2) == ["Left Half", "Left Two Thirds"])
        #expect(ranked("left").contains("Bottom Left"))
        #expect(ranked("mx").first == "Maximize")
    }

    @Test("all tokens must match")
    func tokens() {
        #expect(ranked("left thirds") == ["Left Two Thirds"])
        #expect(ranked("zzz").isEmpty)
    }

    @Test("empty query keeps the original order")
    func empty() {
        #expect(ranked("  ") == titles)
    }

    @Test("keywords are searchable")
    func keywords() {
        #expect(FuzzyMatcher.score(query: "monitor", candidate: "Next Display", keywords: ["monitor"]) != nil)
        #expect(FuzzyMatcher.score(query: "58%", candidate: "Left 58") != nil)
    }
}
