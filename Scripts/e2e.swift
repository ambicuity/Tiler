// End-to-end tests for Tiler against real windows on this Mac.
//
//   Scripts/build-app.sh && swift Scripts/e2e.swift
//   E2E_ONLY=unsnap swift Scripts/e2e.swift     # trace the unsnap drag frame by frame
//   E2E_STORE=1 swift Scripts/e2e.swift         # the App Store build (Scripts/build-appstore.sh)
//
// The App Store build needs the "Tiler" shortcut in Shortcuts, and permission to run it: macOS
// asks on the first run. It is opened through Launch Services, so that permission is its own.
//
// The runner must have Accessibility access (run it from a terminal app that has it).
// It builds a small fixture app (Scripts/e2e-fixture.swift) into a temporary folder and
// drives *its* windows — the user's own windows are never touched. Tiler is launched as a
// child process (inheriting this terminal's Accessibility trust) with an in-memory
// configuration: default 8 pt gap and margin, Smart Snap off for determinism. Real
// keyboard and mouse events are posted, and every resulting frame is compared with the
// geometry formula. A Tiler instance that was already running is relaunched at the end.
//
// Synthetic key events change the system's idea of which modifiers are held. The runner
// releases ⌃⌥⇧⌘ after every key and posts mouse events without modifiers; otherwise a
// later click would arrive as ⌃-click (a right-click) — for the user too.
import AppKit
import ApplicationServices

// MARK: - Harness

setvbuf(stdout, nil, _IONBF, 0)
guard AXIsProcessTrusted() else {
    print("✘ This runner needs Accessibility access. Run it from a terminal app that has it.")
    exit(2)
}

let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let isStore = ProcessInfo.processInfo.environment["E2E_STORE"] == "1"
let tilerApp = repo.appending(path: isStore ? "build/appstore/Tiler.app" : "build/Tiler.app")
let tilerBinary = tilerApp.appending(path: "Contents/MacOS/Tiler")
/// Moves through Shortcuts take about a quarter of a second each, and pinning takes two.
let extraSettle = isStore ? 0.7 : 0
guard FileManager.default.isExecutableFile(atPath: tilerBinary.path) else {
    print("✘ \(tilerBinary.path) not found — run Scripts/build-app.sh first.")
    exit(2)
}
let only = ProcessInfo.processInfo.environment["E2E_ONLY"]

var passed = 0, failed = 0, skipped = 0
func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
func describe(_ r: CGRect) -> String { "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))×\(Int(r.height))" }

func matches(_ a: CGRect, _ b: CGRect, tolerance: Double = 2) -> Bool {
    abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
        && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
}

func check(_ name: String, _ actual: CGRect?, _ expected: CGRect) {
    guard let actual else {
        failed += 1
        print("✘ \(name): window frame unavailable")
        return
    }
    let ok = matches(actual, expected)
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "✔" : "✘") \(name)\(ok ? "" : "  expected \(describe(expected)), got \(describe(actual))")")
}

func expect(_ name: String, _ condition: Bool, _ detail: String = "") {
    if condition { passed += 1 } else { failed += 1 }
    print("\(condition ? "✔" : "✘") \(name)\(condition || detail.isEmpty ? "" : "  \(detail)")")
}

func skip(_ name: String, _ reason: String) {
    skipped += 1
    print("– \(name) (skipped: \(reason))")
}

func run(_ executable: String, _ arguments: [String]) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.standardError
    do { try process.run() } catch { return -1 }
    process.waitUntilExit()
    return process.terminationStatus
}

// MARK: - Geometry (mirrors TilerKit.WindowGeometry.frame)

let primary = NSScreen.screens[0]
let cocoaVisible = primary.visibleFrame
let visible = CGRect(x: cocoaVisible.minX, y: primary.frame.maxY - cocoaVisible.maxY, width: cocoaVisible.width, height: cocoaVisible.height)
let screenFrame = CGRect(x: 0, y: 0, width: primary.frame.width, height: primary.frame.height)
let gap = 8.0, margin = 8.0
let inner = visible.insetBy(dx: margin, dy: margin)
let third = 1.0 / 3.0

func unitFrame(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
    let t = 0.0005, half = gap / 2
    var minX = inner.minX + x * inner.width, maxX = inner.minX + (x + w) * inner.width
    var minY = inner.minY + y * inner.height, maxY = inner.minY + (y + h) * inner.height
    if x > t { minX += half }
    if x + w < 1 - t { maxX -= half }
    if y > t { minY += half }
    if y + h < 1 - t { maxY -= half }
    let x0 = minX.rounded(), x1 = max(maxX.rounded(), x0 + 1)
    let y0 = minY.rounded(), y1 = max(maxY.rounded(), y0 + 1)
    return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
}

// MARK: - Input

let control: CGEventFlags = [.maskControl, .maskAlternate]
let arrowKeys: Set<CGKeyCode> = [123, 124, 125, 126]
/// Left/right control, option, shift, command, and fn.
let modifierKeyCodes: [CGKeyCode] = [59, 62, 58, 61, 56, 60, 55, 54, 63]

func releaseModifiers() {
    for code in modifierKeyCodes {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
        event?.flags = []
        event?.post(tap: .cghidEventTap)
    }
}

func key(_ code: CGKeyCode, _ flags: CGEventFlags = [], settle: Double = 0.5) {
    // A hardware arrow key always carries the fn and numeric-pad flags; without them the
    // system does not match ⌃⌥-arrow hotkeys.
    let all = arrowKeys.contains(code) ? flags.union([.maskSecondaryFn, .maskNumericPad]) : flags
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
        event?.flags = all
        event?.post(tap: .cghidEventTap)
    }
    releaseModifiers()
    pause(settle + extraSettle)
}

func type(_ text: String) {
    for character in text.utf16 {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            var unit = character
            event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
            event?.flags = []
            event?.post(tap: .cghidEventTap)
        }
        pause(0.03)
    }
}

func mouse(_ type: CGEventType, _ point: CGPoint) {
    let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
    event?.flags = [] // never a ⌃-click
    event?.post(tap: .cghidEventTap)
}

releaseModifiers()

// MARK: - Fixture app

let work = FileManager.default.temporaryDirectory.appending(path: "TilerE2E-\(ProcessInfo.processInfo.processIdentifier)")
let fixtureBundle = work.appending(path: "TilerE2EFixture.app")
let fixtureID = "app.tiler.e2e-fixture"
let fixtureName = "TilerE2EFixture"
try FileManager.default.createDirectory(at: fixtureBundle.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
let plist: [String: Any] = [
    "CFBundleIdentifier": fixtureID, "CFBundleName": fixtureName, "CFBundleExecutable": fixtureName,
    "CFBundlePackageType": "APPL", "LSMinimumSystemVersion": "26.0",
]
try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    .write(to: fixtureBundle.appending(path: "Contents/Info.plist"))
print("Building the fixture app…")
guard run("/usr/bin/xcrun", ["swiftc", "-O", "-swift-version", "5",
                             repo.appending(path: "Scripts/e2e-fixture.swift").path,
                             "-o", fixtureBundle.appending(path: "Contents/MacOS/\(fixtureName)").path]) == 0 else {
    print("✘ Could not build the fixture app")
    exit(2)
}

let fixture = Process()
fixture.executableURL = fixtureBundle.appending(path: "Contents/MacOS/\(fixtureName)")
try fixture.run()
pause(2.0)
let fixtureAX = AXUIElementCreateApplication(fixture.processIdentifier)
let fixtureApp = NSRunningApplication(processIdentifier: fixture.processIdentifier)

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

/// Finds a fixture window by its accessibility identifier. Waits briefly for the fixture
/// to finish launching.
func fixtureWindow(_ identifier: String, timeout: Double = 5) -> AXUIElement? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        // AXWindows has intermittently come back empty while AXChildren still listed
        // the windows, so search both.
        let candidates = ["AXWindows", "AXChildren"].flatMap { name in
            ((attribute(fixtureAX, name) as? [AnyObject]) ?? []).map { unsafeDowncast($0, to: AXUIElement.self) }
        }
        if let match = candidates.first(where: { (attribute($0, kAXIdentifierAttribute) as? String) == identifier }) {
            return match
        }
        pause(0.25)
    }
    return nil
}

func frame(_ window: AXUIElement) -> CGRect? {
    guard let p = attribute(window, kAXPositionAttribute), let s = attribute(window, kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &point)
    AXValueGetValue(s as! AXValue, .cgSize, &size)
    return CGRect(origin: point, size: size)
}

func setFrame(_ window: AXUIElement, _ rect: CGRect) {
    var size = rect.size, origin = rect.origin
    AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
    AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
    AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
    pause(0.2)
}

func focus(_ window: AXUIElement) {
    fixtureApp?.activate()
    AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
    pause(0.4)
}

/// Drags the window by its title bar to `target`, dwelling so the preview appears.
/// Returns the front-to-back owners of layer-0 windows observed while dwelling.
@discardableResult
func drag(_ window: AXUIElement, to target: CGPoint, trace: Bool = false) -> [String] {
    guard let start = frame(window).map({ CGPoint(x: $0.midX, y: $0.minY + 12) }) else { return [] }
    if trace { print("  grab at \(Int(start.x)),\(Int(start.y)); window \(frame(window).map(describe) ?? "?")") }
    mouse(.leftMouseDown, start)
    pause(0.12)
    for i in 1...40 {
        let t = Double(i) / 40
        mouse(.leftMouseDragged, CGPoint(x: start.x + (target.x - start.x) * t, y: start.y + (target.y - start.y) * t))
        usleep(12_000)
        if trace, [1, 2, 3, 5, 8, 16, 30, 40].contains(i) { print("  step \(i): \(frame(window).map(describe) ?? "?")") }
    }
    for _ in 0..<5 {
        mouse(.leftMouseDragged, target)
        usleep(80_000)
    }
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let order = list.filter { ($0["kCGWindowLayer"] as? Int) == 0 }.compactMap { $0["kCGWindowOwnerName"] as? String }
    mouse(.leftMouseUp, target)
    pause(1.0 + extraSettle)
    if trace { print("  after release: \(frame(window).map(describe) ?? "?")") }
    return order
}

// MARK: - Tiler process

let tilerID = isStore ? "engineer.riteshrana.tiler" : "app.tiler.Tiler"
let wasRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: tilerID).isEmpty
// Either edition would answer the same shortcuts, so neither may be running.
for id in ["app.tiler.Tiler", "engineer.riteshrana.tiler"] {
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: id) { app.terminate() }
}
pause(1.0)

/// The running copy under test, however it was started.
struct TilerProcess {
    let app: NSRunningApplication
    var processIdentifier: pid_t { app.processIdentifier }
    func terminate() { app.terminate() }
    func waitUntilExit() {
        let deadline = Date().addingTimeInterval(5)
        while !app.isTerminated, Date() < deadline { pause(0.1) }
    }
}

struct LaunchFailure: Error {}

func launchTiler(_ extra: [String] = []) throws -> TilerProcess {
    let arguments = ["--ui-testing", "--skip-onboarding", "--no-smart-snap"] + extra
    var app: NSRunningApplication?
    if isStore {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = arguments
        configuration.activates = false
        configuration.createsNewApplicationInstance = true
        var isDone = false
        NSWorkspace.shared.openApplication(at: tilerApp, configuration: configuration) { opened, _ in
            DispatchQueue.main.async { app = opened; isDone = true }
        }
        let deadline = Date().addingTimeInterval(10)
        while !isDone, Date() < deadline { pause(0.1) }
        pause(5) // setup check and warm-up run
    } else {
        let process = Process()
        process.executableURL = tilerBinary
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        pause(2.5)
        app = NSRunningApplication(processIdentifier: process.processIdentifier)
    }
    guard let app else { throw LaunchFailure() }
    return TilerProcess(app: app)
}

var tiler = try launchTiler()

func finish() -> Never {
    releaseModifiers()
    tiler.terminate()
    fixture.terminate()
    pause(0.5)
    try? FileManager.default.removeItem(at: work)
    if wasRunning { NSWorkspace.shared.open(tilerApp) }
    print("\n\(passed) passed, \(failed) failed, \(skipped) skipped")
    exit(failed == 0 ? 0 : 1)
}

guard let window = fixtureWindow("Tiler E2E Main"),
      let minSizeWindow = fixtureWindow("Tiler E2E MinSize"),
      let fixedWindow = fixtureWindow("Tiler E2E Fixed")
else {
    print("✘ The fixture app's windows are not visible to Accessibility")
    failed += 1
    finish()
}
let start = CGRect(x: visible.minX + 220, y: visible.minY + 160, width: 800, height: 500)

print("Display: \(describe(visible)) visible · gap \(Int(gap)) · margin \(Int(margin))\n")

func unsnapScenario(trace: Bool) {
    setFrame(window, start)
    focus(window)
    key(123, control)
    if trace { print("  snapped with ⌃⌥←: \(frame(window).map(describe) ?? "?")") }
    drag(window, to: CGPoint(x: screenFrame.midX, y: screenFrame.midY), trace: trace)
    let unsnapped = frame(window)
    expect("Dragging a snapped window out restores its earlier size (800×500)",
           unsnapped.map { abs($0.width - 800) <= 2 && abs($0.height - 500) <= 2 } ?? false,
           "got \(unsnapped.map(describe) ?? "?")")
}

if only == "unsnap" {
    print("Unsnap trace")
    unsnapScenario(trace: true)
    finish()
}

/// Drives Settings › Layouts with real clicks: the default first layout is Two Columns
/// (Left, Right). Checks that the canvas regions respond where they are drawn.
func layoutEditorTests() {
    print("\nLayout editor (Settings › Layouts)")
    tiler.terminate()
    tiler.waitUntilExit()
    guard let editorTiler = try? launchTiler(["--open-settings"]) else {
        expect("Tiler launches with Settings open", false)
        return
    }
    tiler = editorTiler
    let axTiler = AXUIElementCreateApplication(tiler.processIdentifier)

    func kids(_ element: AXUIElement) -> [AXUIElement] {
        ((attribute(element, kAXChildrenAttribute) as? [AnyObject]) ?? []).map { unsafeDowncast($0, to: AXUIElement.self) }
    }
    func all(_ root: AXUIElement) -> [AXUIElement] {
        var out: [AXUIElement] = []
        func walk(_ element: AXUIElement, _ depth: Int) {
            out.append(element)
            if depth < 45 { kids(element).forEach { walk($0, depth + 1) } }
        }
        walk(root, 0)
        return out
    }
    func texts(_ element: AXUIElement) -> [String] {
        [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { attribute(element, $0) as? String }
    }
    func click(_ point: CGPoint) {
        mouse(.leftMouseDown, point)
        mouse(.leftMouseUp, point)
        pause(0.8)
    }
    func dragMouse(from a: CGPoint, to b: CGPoint) {
        mouse(.leftMouseDown, a)
        pause(0.1)
        for i in 1...20 {
            let t = Double(i) / 20
            mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            usleep(15_000)
        }
        mouse(.leftMouseUp, b)
        pause(0.8)
    }

    let windows = ((attribute(axTiler, kAXWindowsAttribute) as? [AnyObject]) ?? []).map { unsafeDowncast($0, to: AXUIElement.self) }
    guard let settings = windows.first(where: { (attribute($0, kAXIdentifierAttribute) as? String) == "TilerSettings" }) else {
        expect("The Settings window opens", false)
        return
    }
    AXUIElementPerformAction(settings, kAXRaiseAction as CFString)
    pause(0.4)
    let sidebarRow = all(settings)
        .filter { (attribute($0, kAXRoleAttribute) as? String) == "AXStaticText" && texts($0).contains("Layouts") }
        .compactMap { element in frame(element).map { (element, $0) } }
        .min { $0.1.minX < $1.1.minX }
    guard let sidebarRow else {
        expect("Layouts appears in the sidebar", false)
        return
    }
    click(CGPoint(x: sidebarRow.1.midX, y: sidebarRow.1.midY))
    pause(1.0)

    func inspector() -> [String] {
        all(settings).flatMap(texts).filter { $0.range(of: #"^Region \d+$"#, options: .regularExpression) != nil }
    }
    func regionValue(_ prefix: String) -> String? {
        all(settings).first { texts($0).contains { $0.hasPrefix(prefix) } }.flatMap { attribute($0, kAXValueAttribute) as? String }
    }
    func regionCount() -> Int {
        Set(all(settings).flatMap(texts).filter { $0.range(of: #"^Region \d+, "#, options: .regularExpression) != nil }).count
    }
    guard let canvas = all(settings).first(where: { texts($0).contains("Layout regions") }).flatMap(frame) else {
        expect("The layout canvas is visible", false)
        return
    }

    click(CGPoint(x: canvas.minX + canvas.width * 0.75, y: canvas.midY))
    expect("Clicking the right region selects Region 2", inspector() == ["Region 2"], "inspector shows \(inspector())")
    click(CGPoint(x: canvas.minX + canvas.width * 0.25, y: canvas.midY))
    expect("Clicking the left region selects Region 1", inspector() == ["Region 1"], "inspector shows \(inspector())")

    // Region 1 is selected: drag its right-edge handle from 50% to about 62%.
    let handle = CGPoint(x: canvas.minX + canvas.width * 0.5 - 4, y: canvas.midY)
    dragMouse(from: handle, to: CGPoint(x: handle.x + canvas.width * 0.12, y: handle.y))
    let resized = regionValue("Region 1,") ?? "?"
    let resizedPercent = Int(resized.filter(\.isNumber)) ?? 0
    expect("Dragging a selected region's edge follows the cursor (edge at ~62%)",
           resized.hasPrefix("Left") && (60...64).contains(resizedPercent), "Region 1 is “\(resized)”")
    // Like a splitter, the neighbour across the edge takes up exactly the rest.
    let neighbour = regionValue("Region 2,") ?? "?"
    expect("The neighbouring region resizes with the shared edge",
           neighbour == "Right \(100 - resizedPercent)%", "Region 2 is “\(neighbour)”")

    // Drag the body of Region 2 left by 20% of the canvas: it moves with the cursor,
    // keeping its (now narrower) size.
    let body = CGPoint(x: canvas.minX + canvas.width * 0.85, y: canvas.midY + 30)
    dragMouse(from: body, to: CGPoint(x: body.x - canvas.width * 0.2, y: body.y))
    let moved = regionValue("Region 2,") ?? "?"
    let movedFrame = all(settings).first { texts($0).contains { $0.hasPrefix("Region 2,") } }.flatMap(frame)
    let movedX = movedFrame.map { ($0.minX - canvas.minX) / canvas.width } ?? -1
    let expectedX = Double(resizedPercent) / 100 - 0.2
    expect("Dragging a region's body moves it with the cursor",
           moved == "Column \(100 - resizedPercent)%" && abs(movedX - expectedX) < 0.03,
           "Region 2 is “\(moved)” at x = \(Int((movedX * 100).rounded()))%, expected ≈ \(Int((expectedX * 100).rounded()))%")

    let before = regionCount()
    if let split = all(settings).first(where: { texts($0).contains("Split Side by Side") }) {
        AXUIElementPerformAction(split, kAXPressAction as CFString)
        pause(0.8)
    }
    expect("Split Side by Side adds a region", regionCount() == before + 1, "regions: \(before) → \(regionCount())")

    // Every other preset: each region can be selected by clicking where it is drawn.
    // (Two Columns is skipped — the checks above left its regions overlapping.)
    let presets = ["Main + Sidebar", "Three Columns", "Four Grid", "Focus", "Developer",
                   "Research", "Presentation", "Golden Thirds", "Pillar"]
    for name in presets {
        let row = all(settings)
            .filter { (attribute($0, kAXRoleAttribute) as? String) == "AXStaticText" && texts($0).contains(name) }
            .compactMap { element in frame(element).map { (element, $0) } }
            .min { $0.1.minX < $1.1.minX }
        guard let row else {
            expect("“\(name)” appears in the layout list", false)
            continue
        }
        click(CGPoint(x: row.1.midX, y: row.1.midY))
        pause(0.6)
        let regions = all(settings).compactMap { element -> (label: String, frame: CGRect)? in
            guard let label = texts(element).first(where: { $0.range(of: #"^Region \d+, "#, options: .regularExpression) != nil }),
                  let rect = frame(element) else { return nil }
            return (label, rect)
        }
        var problems: [String] = []
        for region in regions {
            click(CGPoint(x: region.frame.midX, y: region.frame.midY + region.frame.height * 0.2))
            let wanted = String(region.label.prefix { $0 != "," })
            let shown = inspector()
            if shown != [wanted] { problems.append("\(wanted) → inspector \(shown)") }
        }
        expect("All \(regions.count) regions of “\(name)” respond where they are drawn",
               !regions.isEmpty && problems.isEmpty,
               regions.isEmpty ? "no regions found" : problems.joined(separator: "; "))
    }

    // Keyboard editing and Undo on “Three Columns” (Left 33% | Center 34% | Right 33%).
    print("  keyboard editing and undo")
    if let row = all(settings)
        .filter({ (attribute($0, kAXRoleAttribute) as? String) == "AXStaticText" && texts($0).contains("Three Columns") })
        .compactMap({ element in frame(element).map { (element, $0) } })
        .min(by: { $0.1.minX < $1.1.minX }) {
        click(CGPoint(x: row.1.midX, y: row.1.midY))
        pause(0.6)
    }
    guard let first = all(settings).first(where: { texts($0).contains { $0.hasPrefix("Region 1,") } }).flatMap(frame) else {
        expect("Three Columns shows its regions", false)
        return
    }
    click(CGPoint(x: first.midX, y: first.midY + first.height * 0.2)) // selects Region 1 and focuses the canvas
    let command: CGEventFlags = .maskCommand
    key(124, settle: 0.6)
    expect("→ moves the selected region 1% right", regionValue("Region 1,") == "Column 33%", "Region 1 is “\(regionValue("Region 1,") ?? "?")”")
    key(6, command, settle: 0.6)
    expect("⌘Z undoes the move", regionValue("Region 1,") == "Left 33%", "Region 1 is “\(regionValue("Region 1,") ?? "?")”")
    key(6, command.union(.maskShift), settle: 0.6)
    expect("⇧⌘Z redoes it", regionValue("Region 1,") == "Column 33%", "Region 1 is “\(regionValue("Region 1,") ?? "?")”")
    key(6, command, settle: 0.6)

    key(124, .maskAlternate, settle: 0.6)
    expect("⌥→ widens the region and its neighbour gives way",
           regionValue("Region 1,") == "Left 34%" && regionValue("Region 2,") == "Column 33%",
           "Region 1 “\(regionValue("Region 1,") ?? "?")”, Region 2 “\(regionValue("Region 2,") ?? "?")”")
    key(6, command, settle: 0.6)
    expect("⌘Z undoes the resize for both regions",
           regionValue("Region 1,") == "Left 33%" && regionValue("Region 2,") == "Column 34%",
           "Region 1 “\(regionValue("Region 1,") ?? "?")”, Region 2 “\(regionValue("Region 2,") ?? "?")”")

    key(48, settle: 0.6)
    expect("Tab selects the next region", inspector() == ["Region 2"], "inspector shows \(inspector())")
    key(48, .maskShift, settle: 0.6)
    expect("⇧Tab selects the previous region", inspector() == ["Region 1"], "inspector shows \(inspector())")

    let count = regionCount()
    key(51, settle: 0.6)
    expect("⌫ deletes the selected region", regionCount() == count - 1, "regions: \(count) → \(regionCount())")
    key(6, command, settle: 0.8)
    expect("⌘Z brings the deleted region back", regionCount() == count, "regions: \(regionCount())")
}

if only == "editor" {
    layoutEditorTests()
    finish()
}

// MARK: - Keyboard

print("Keyboard shortcuts")
let keyboardCases: [(String, CGKeyCode, CGEventFlags, CGRect)] = [
    ("⌃⌥← Left Half", 123, control, unitFrame(0, 0, 0.5, 1)),
    ("⌃⌥→ Right Half", 124, control, unitFrame(0.5, 0, 0.5, 1)),
    ("⌃⌥↑ Top Half", 126, control, unitFrame(0, 0, 1, 0.5)),
    ("⌃⌥↓ Bottom Half", 125, control, unitFrame(0, 0.5, 1, 0.5)),
    ("⌃⌥U Top Left", 32, control, unitFrame(0, 0, 0.5, 0.5)),
    ("⌃⌥I Top Right", 34, control, unitFrame(0.5, 0, 0.5, 0.5)),
    ("⌃⌥J Bottom Left", 38, control, unitFrame(0, 0.5, 0.5, 0.5)),
    ("⌃⌥K Bottom Right", 40, control, unitFrame(0.5, 0.5, 0.5, 0.5)),
    ("⌃⌥D Left Third", 2, control, unitFrame(0, 0, third, 1)),
    ("⌃⌥F Center Third", 3, control, unitFrame(third, 0, third, 1)),
    ("⌃⌥G Right Third", 5, control, unitFrame(2 * third, 0, third, 1)),
    ("⌃⌥E Left Two Thirds", 14, control, unitFrame(0, 0, 2 * third, 1)),
    ("⌃⌥T Right Two Thirds", 17, control, unitFrame(third, 0, 2 * third, 1)),
    ("⌃⌥↩ Maximize", 36, control, unitFrame(0, 0, 1, 1)),
    ("⌃⌥⇧↑ Almost Maximize", 126, control.union(.maskShift), unitFrame(0.05, 0.05, 0.9, 0.9)),
    ("⌃⌥C Center", 8, control, CGRect(x: (inner.midX - 400).rounded(), y: (inner.midY - 250).rounded(), width: 800, height: 500)),
]
for (name, code, flags, expected) in keyboardCases {
    setFrame(window, start)
    focus(window)
    key(code, flags)
    check(name, frame(window), expected)
}

setFrame(window, start)
focus(window)
key(24, control)
check("⌃⌥= Make Larger", frame(window), CGRect(x: start.minX - 30, y: start.minY - 30, width: 860, height: 560))
key(27, control)
check("⌃⌥- Make Smaller", frame(window), start)

// MARK: - Windows that refuse the zone's size

print("\nWindows that refuse the zone's size")
let leftThird = unitFrame(0, 0, third, 1), rightThird = unitFrame(2 * third, 0, third, 1)
setFrame(minSizeWindow, CGRect(x: visible.minX + 300, y: visible.minY + 200, width: 760, height: 480))
focus(minSizeWindow)
key(2, control)
check("Min-width window in Left Third is pinned flush left", frame(minSizeWindow),
      CGRect(x: leftThird.minX, y: leftThird.minY, width: 700, height: leftThird.height))
key(5, control)
check("Min-width window in Right Third is pinned flush right", frame(minSizeWindow),
      CGRect(x: rightThird.maxX - 700, y: rightThird.minY, width: 700, height: rightThird.height))

let leftHalf = unitFrame(0, 0, 0.5, 1), rightHalf = unitFrame(0.5, 0, 0.5, 1)
setFrame(fixedWindow, CGRect(x: visible.minX + 360, y: visible.minY + 240, width: 600, height: 400))
focus(fixedWindow)
// A fixed-size window keeps whatever size it has (content plus title bar).
let fixedSize = frame(fixedWindow)?.size ?? CGSize(width: 600, height: 400)
key(123, control)
check("Fixed-size window in Left Half: flush left, vertically centered", frame(fixedWindow),
      CGRect(x: leftHalf.minX, y: (leftHalf.midY - fixedSize.height / 2).rounded(), width: fixedSize.width, height: fixedSize.height))
key(124, control)
check("Fixed-size window in Right Half: flush right, vertically centered", frame(fixedWindow),
      CGRect(x: rightHalf.maxX - fixedSize.width, y: (rightHalf.midY - fixedSize.height / 2).rounded(), width: fixedSize.width, height: fixedSize.height))

// MARK: - History

print("\nHistory")
let original = CGRect(x: visible.minX + 180, y: visible.minY + 120, width: 760, height: 480)
setFrame(window, original)
focus(window)
key(123, control)
key(32, control)
key(6, control)
check("⌃⌥Z Undo returns to the previous placement", frame(window), unitFrame(0, 0, 0.5, 1))
key(51, control)
check("⌃⌥⌫ Restore returns to the pre-Tiler frame", frame(window), original)

setFrame(window, start)
focus(window)
key(124, control)
let byHand = CGRect(x: visible.minX + 300, y: visible.minY + 200, width: 700, height: 450)
setFrame(window, byHand)
key(123, control)
key(51, control)
check("⌃⌥⌫ after a manual move restores the manual frame", frame(window), byHand)

// MARK: - Repeat cycling

print("\nRepeat cycling")
setFrame(window, start)
focus(window)
key(123, control)
check("⌃⌥← once → ½", frame(window), unitFrame(0, 0, 0.5, 1))
key(123, control)
check("⌃⌥← twice → ⅔", frame(window), unitFrame(0, 0, 2 * third, 1))
key(123, control)
check("⌃⌥← three times → ⅓", frame(window), unitFrame(0, 0, third, 1))
key(123, control)
check("⌃⌥← four times → ½ again", frame(window), unitFrame(0, 0, 0.5, 1))

// MARK: - Snap Mode and palette

print("\nSnap Mode and Command Palette")
setFrame(window, start)
focus(window)
key(49, control, settle: 0.9)
key(19, settle: 0.8) // "2" → second zone of the first set (Right Half)
check("⌃⌥Space then 2 → Right Half", frame(window), unitFrame(0.5, 0, 0.5, 1))
setFrame(window, start)
focus(window)
key(44, control, settle: 0.9)
type("left half")
pause(0.4)
key(36, settle: 0.9)
check("⌃⌥/ “left half” ⏎ → Left Half", frame(window), unitFrame(0, 0, 0.5, 1))

// MARK: - Drag to snap

print("\nDrag to snap")
let nativeTiling: Bool = {
    let domain = "com.apple.WindowManager" as CFString
    CFPreferencesAppSynchronize(domain)
    let edge = CFPreferencesCopyAppValue("EnableTilingByEdgeDrag" as CFString, domain) as? Bool ?? true
    let top = CFPreferencesCopyAppValue("EnableTopTilingByEdgeDrag" as CFString, domain) as? Bool ?? true
    return edge || top
}()
if nativeTiling {
    print("  macOS edge tiling is ON (System Settings › Desktop & Dock). macOS then decides where")
    print("  edge-dragged windows land, so frame checks for edge and corner drags are skipped.")
}

let dragCases: [(String, CGPoint, CGRect)] = [
    ("Drag to left edge → Left Half", CGPoint(x: screenFrame.minX + 1, y: screenFrame.midY), unitFrame(0, 0, 0.5, 1)),
    ("Drag to right edge → Right Half", CGPoint(x: screenFrame.maxX - 1, y: screenFrame.midY), unitFrame(0.5, 0, 0.5, 1)),
    ("Drag to top edge → Maximize", CGPoint(x: screenFrame.midX, y: screenFrame.minY + 1), unitFrame(0, 0, 1, 1)),
    ("Drag to top-left corner → Top Left", CGPoint(x: screenFrame.minX + 1, y: screenFrame.minY + 30), unitFrame(0, 0, 0.5, 0.5)),
    ("Drag to bottom edge, center → Center Third", CGPoint(x: screenFrame.midX, y: screenFrame.maxY - 1), unitFrame(third, 0, third, 1)),
]
for (index, (name, target, expected)) in dragCases.enumerated() {
    setFrame(window, start)
    focus(window)
    let order = drag(window, to: target)
    if index == 0 {
        if let tilerIndex = order.firstIndex(of: "Tiler") {
            expect("Snap preview is ordered directly below the dragged window",
                   tilerIndex > 0 && order[tilerIndex - 1] == fixtureName,
                   "front-to-back: \(order.prefix(4).joined(separator: " > "))")
        } else {
            expect("Snap preview appears while dragging", false, "no Tiler window on screen during the drag")
        }
    }
    if nativeTiling {
        skip(name, "macOS edge tiling decides — landed at \(frame(window).map(describe) ?? "?")")
    } else {
        check(name, frame(window), expected)
    }
}

setFrame(window, start)
focus(window)
drag(window, to: CGPoint(x: screenFrame.midX, y: screenFrame.midY))
let dropped = frame(window)
expect("A window dragged to mid-screen moves but keeps its size",
       dropped.map { $0.size == start.size && !matches($0, start) } ?? false,
       "ended at \(dropped.map(describe) ?? "?")")

if isStore {
    skip("Dragging a snapped window out restores its earlier size", "not part of the App Store edition")
} else {
    unsnapScenario(trace: false)
}

// MARK: - Ignored apps

print("\nIgnored apps (Tiler relaunched with the fixture app ignored)")
tiler.terminate()
tiler.waitUntilExit()
tiler = try launchTiler(["--ignore-bundle", fixtureID])
setFrame(window, start)
focus(window)
key(123, control)
check("⌃⌥← does nothing while the app is ignored", frame(window), start)
setFrame(window, start)
focus(window)
drag(window, to: CGPoint(x: screenFrame.minX + 1, y: screenFrame.midY))
let ignoredDrop = frame(window)
expect("Dragging an ignored app's window moves it but Tiler doesn't snap it",
       ignoredDrop.map { !matches($0, start) && !matches($0, unitFrame(0, 0, 0.5, 1)) } ?? false,
       "ended at \(ignoredDrop.map(describe) ?? "?")")

layoutEditorTests()

finish()
