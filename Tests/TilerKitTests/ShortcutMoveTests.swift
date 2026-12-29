import CoreGraphics
import Foundation
import Testing
@testable import TilerKit

@Suite("App Store edition: moves through Shortcuts")
struct ShortcutMoveTests {
    @Test("encodes whole points from the display's top left")
    func encodesRoundedFrame() throws {
        let request = ShortcutMoveRequest(appName: "Safari", index: 2, frame: CGRect(x: -100.4, y: 25.5, width: 959.6, height: 1055))
        let object = try #require(JSONSerialization.jsonObject(with: Data(request.json().utf8)) as? [String: Any])
        #expect(object["app"] as? String == "Safari")
        #expect(object["index"] as? Int == 2)
        #expect(object["x"] as? Int == -100)
        #expect(object["y"] as? Int == 26)
        #expect(object["w"] as? Int == 960)
        #expect(object["h"] as? Int == 1055)
    }

    @Test("app names survive encoding unchanged", arguments: ["Quote\"d", "Back\\slash", "New\nline", "Café “Ünï” 日本"])
    func encodesAppName(name: String) throws {
        let json = try ShortcutMoveRequest(appName: name, index: 1, frame: .zero).json()
        let object = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(object["app"] as? String == name)
    }

    @Test("counts the windows of every process with the app's name, front to back, from 1")
    func windowIndex() {
        let order: [(id: UInt32, pid: Int32)] = [(10, 1), (20, 2), (11, 1), (21, 2), (12, 1)]
        #expect(ShortcutMoveRequest.index(of: 10, pids: [1], in: order) == 1)
        #expect(ShortcutMoveRequest.index(of: 12, pids: [1], in: order) == 3)
        #expect(ShortcutMoveRequest.index(of: 21, pids: [2], in: order) == 2)
        // Two copies of one app: Shortcuts merges their windows.
        #expect(ShortcutMoveRequest.index(of: 21, pids: [1, 2], in: order) == 4)
        #expect(ShortcutMoveRequest.index(of: 99, pids: [1], in: order) == nil)
        #expect(ShortcutMoveRequest.index(of: 10, pids: [2], in: order) == nil)
    }

    @Test("a sheet is centered inside the larger window behind it")
    func sheets() {
        let parent = CGRect(x: 100, y: 100, width: 800, height: 600)
        #expect(SheetHeuristic.isSheet(CGRect(x: 350, y: 250, width: 300, height: 200), over: parent))
        // A second document window that merely overlaps is a window in its own right.
        #expect(!SheetHeuristic.isSheet(CGRect(x: 160, y: 250, width: 300, height: 200), over: parent))
        #expect(!SheetHeuristic.isSheet(CGRect(x: 350, y: 550, width: 300, height: 200), over: parent))
        #expect(!SheetHeuristic.isSheet(parent, over: parent))
    }

    @Test("a window covering the whole display is full screen; a maximized one isn't")
    func fullscreen() {
        let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(FullscreenHeuristic.isFullscreen(display, displayFrame: display, visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949)))
        // Beside a notch, full-screen windows start below the camera housing.
        #expect(FullscreenHeuristic.isFullscreen(CGRect(x: 0, y: 32, width: 1512, height: 950), displayFrame: display, visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 879)))
        #expect(!FullscreenHeuristic.isFullscreen(CGRect(x: 0, y: 33, width: 1512, height: 879), displayFrame: display, visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 879)))
        #expect(!FullscreenHeuristic.isFullscreen(CGRect(x: 0, y: 33, width: 1512, height: 949), displayFrame: display, visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949)))
    }
}
