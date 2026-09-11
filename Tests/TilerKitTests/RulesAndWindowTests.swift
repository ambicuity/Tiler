import CoreGraphics
import Testing
@testable import TilerKit

@Suite("AppRuleMatcher")
struct AppRuleMatcherTests {
    let safariRight = AppRule(bundleIdentifier: "com.apple.Safari", appName: "Safari", action: .snap(.rightHalf))
    let safariDocs = AppRule(bundleIdentifier: "com.apple.Safari", appName: "Safari", titleMatch: TitleMatch(pattern: "Docs"), trigger: .everyNewWindow, action: .snap(.leftHalf))

    @Test("first match wins, top to bottom")
    func order() {
        let rules = [safariDocs, safariRight]
        #expect(AppRuleMatcher.firstMatch(in: rules, bundleIdentifier: "com.apple.Safari", title: "Swift Docs", event: .firstWindowAfterLaunch)?.id == safariDocs.id)
        #expect(AppRuleMatcher.firstMatch(in: rules, bundleIdentifier: "com.apple.Safari", title: "News", event: .firstWindowAfterLaunch)?.id == safariRight.id)
    }

    @Test("disabled rules never match")
    func disabled() {
        var rule = safariRight
        rule.isEnabled = false
        #expect(AppRuleMatcher.firstMatch(in: [rule], bundleIdentifier: "com.apple.Safari", title: nil, event: .firstWindowAfterLaunch) == nil)
    }

    @Test("launch-only rules ignore later windows")
    func triggers() {
        #expect(AppRuleMatcher.firstMatch(in: [safariRight], bundleIdentifier: "com.apple.Safari", title: nil, event: .newWindow) == nil)
        #expect(AppRuleMatcher.firstMatch(in: [safariDocs], bundleIdentifier: "com.apple.Safari", title: "docs", event: .newWindow) != nil)
    }

    @Test("other apps never match")
    func otherApp() {
        #expect(AppRuleMatcher.firstMatch(in: [safariRight], bundleIdentifier: "com.apple.Terminal", title: nil, event: .firstWindowAfterLaunch) == nil)
    }

    @Test("title matching modes are case-insensitive", arguments: [
        (TitleMatch.Mode.contains, "docs", "Swift Docs — Safari", true),
        (.prefix, "swift", "Swift Docs", true),
        (.prefix, "docs", "Swift Docs", false),
        (.exact, "inbox", "Inbox", true),
        (.exact, "inbox", "Inbox (3)", false),
    ])
    func titleModes(mode: TitleMatch.Mode, pattern: String, title: String, expected: Bool) {
        #expect(TitleMatch(mode: mode, pattern: pattern).matches(title) == expected)
    }

    @Test("empty pattern matches, nil title does not match a real pattern")
    func titleEdgeCases() {
        #expect(TitleMatch(pattern: "  ").matches(nil))
        #expect(!TitleMatch(pattern: "a").matches(nil))
    }
}

@Suite("WindowClassifier")
struct WindowClassifierTests {
    @Test("standard windows are manageable")
    func standard() {
        #expect(WindowClassifier.classify(WindowSnapshot()) == .manageable(resizable: true))
        #expect(WindowClassifier.classify(WindowSnapshot(isSizeSettable: false)) == .manageable(resizable: false))
    }

    @Test("inappropriate windows are ignored with a reason", arguments: [
        (WindowSnapshot(isMinimized: true), WindowIgnoreReason.minimized),
        (WindowSnapshot(isFullscreen: true), .fullscreen),
        (WindowSnapshot(role: "AXSheet"), .sheet),
        (WindowSnapshot(subrole: "AXDialog"), .dialog),
        (WindowSnapshot(subrole: "AXFloatingWindow"), .utilityPanel),
        (WindowSnapshot(subrole: "AXSystemFloatingWindow"), .utilityPanel),
        (WindowSnapshot(role: "AXButton"), .notAWindow),
        (WindowSnapshot(bundleIdentifier: "com.apple.dock"), .systemWindow),
        (WindowSnapshot(isPositionSettable: false), .notMovable),
        (WindowSnapshot(frame: nil), .noFrame),
        (WindowSnapshot(isAppHidden: true), .hiddenApp),
        (WindowSnapshot(isOwnProcess: true), .ownWindow),
    ])
    func ignored(snapshot: WindowSnapshot, reason: WindowIgnoreReason) {
        #expect(WindowClassifier.classify(snapshot) == .ignored(reason))
        #expect(!reason.message.isEmpty)
    }
}

@Suite("WindowHistory")
struct WindowHistoryTests {
    @Test("undo pops the most recent placement")
    func undo() {
        var history = WindowHistory<String>(limit: 5)
        history.record("a", previousFrame: CGRect(x: 1, y: 1, width: 10, height: 10))
        history.record("b", previousFrame: CGRect(x: 2, y: 2, width: 10, height: 10))
        #expect(history.popUndo()?.key == "b")
        #expect(history.popUndo()?.key == "a")
        #expect(history.popUndo() == nil)
    }

    @Test("original frame is the first one recorded")
    func original() {
        var history = WindowHistory<String>()
        history.record("a", previousFrame: CGRect(x: 1, y: 1, width: 10, height: 10))
        history.record("a", previousFrame: CGRect(x: 5, y: 5, width: 50, height: 50))
        #expect(history.originalFrame(for: "a") == CGRect(x: 1, y: 1, width: 10, height: 10))
        history.forget("a")
        #expect(history.originalFrame(for: "a") == nil)
        #expect(!history.canUndo)
    }

    @Test("history is bounded")
    func bounded() {
        var history = WindowHistory<Int>(limit: 3)
        for i in 0..<10 {
            history.record(i, previousFrame: .zero)
        }
        #expect(history.undoStack.count == 3)
        #expect(history.undoStack.map(\.key) == [7, 8, 9])
        #expect(history.originalFrame(for: 0) == nil)
        #expect(history.originalFrame(for: 9) != nil)
    }
}
