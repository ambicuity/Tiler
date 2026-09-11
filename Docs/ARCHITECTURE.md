# Tiler Architecture

Tiler is a native macOS 26 menu bar utility written in Swift 6 (strict concurrency),
SwiftUI and AppKit. There is no web view, no JavaScript and no network code.

```
┌────────────────────────── Tiler.app (target "Tiler") ───────────────────────────┐
│ App            TilerApp · AppDelegate · AppEnvironment (composition root)        │
│                MenuBarController (NSStatusItem + NSPopover)                      │
│ UI             Settings (NavigationSplitView) · MenuBarPopover · Onboarding ·    │
│                LayoutEditor · SnapMode · CommandPalette · Diagnostics ·          │
│                DesignSystem                                                      │
│ Commands       CommandExecutor  ◀── shortcuts, popover, palette, snap mode, UI  │
│ WindowEngine   WindowManager · WindowRef · WindowMover · WindowResolver ·        │
│                WindowObserver · WindowSnapshotReader                             │
│ SnapEngine     DragSnapController · SnapPreviewWindow                            │
│ LayoutEngine   LayoutRunner · LayoutCapture                                      │
│ Profiles       AppRuleEngine                                                     │
│ DisplayEngine  DisplayManager (NSScreen → DisplayDescriptor)                     │
│ Accessibility  AccessibilityManager · PermissionMonitor                          │
│ Shortcuts      HotKeyCenter (Carbon) · SystemHotKeys · KeyNames                  │
│ State          SettingsStore (persistent) · RuntimeState · NoticeCenter          │
└──────────────────────────────────┬───────────────────────────────────────────────┘
                                   │ depends on (pure, no AppKit)
┌──────────────────────────── TilerKit (library) ──────────────────────────────────┐
│ Geometry       UnitRect · WindowGeometry · CoordinateConverter · DisplayDescriptor │
│                DisplayGraph                                                      │
│ SnapEngine     SnapRegion · SnapZone · SnapConfiguration · SnapEngine ·          │
│                SnapCandidate · SmartSnapAdvisor                                  │
│ LayoutEngine   Layout · LayoutRegion · LayoutPresets · LayoutEditing ·           │
│                LayoutPlanner · WindowAssignment                                  │
│ Profiles       Profile · AppRule · AppRuleMatcher · BehaviorSettings             │
│ Window model   WindowSnapshot · WindowClassifier · WindowHistory                 │
│ Shortcuts      KeyCombo · ShortcutBinding · DefaultShortcuts ·                   │
│                ShortcutConflictDetector                                          │
│ Commands       TilerCommand · CommandCatalog · CommandSearch                     │
│ Persistence    TilerConfiguration · ConfigurationStore · FileConfigurationStore ·│
│                ConfigurationMigrator                                             │
│ Logging        Log (os.Logger categories)                                        │
└──────────────────────────────────────────────────────────────────────────────────┘
```

**Rule:** every calculation that decides *where a window goes* lives in TilerKit and is unit
tested. The app target only gathers inputs (AX, NSScreen, events) and applies outputs.
SwiftUI views never touch AX; they call `CommandExecutor` or stores.

## 1. Canonical coordinate model

All engine geometry uses **one** space: the global *Quartz/Accessibility* space.

- Origin at the **top-left of the primary display** (the one with the menu bar at login
  — `NSScreen.screens[0]`), x grows right, **y grows down**.
- Displays left of / above the primary have **negative** coordinates.
- Units are **points**, never pixels; `DisplayDescriptor.scale` is informational (Retina ×2
  vs ×1 does not change placement math, which matches how AX positions windows).

This is the space `AXPosition`/`AXSize` use, so frames can be applied without conversion.
AppKit's Cocoa space (bottom-left origin, y up) appears in exactly two places — reading
`NSScreen.frame/visibleFrame` and positioning Tiler's own overlay windows — and both go
through `CoordinateConverter` (pure, tested with negative & stacked arrangements).

`visibleFrame` excludes the menu bar and Dock per display, so layouts respect them.
Portrait/rotated displays need no special casing: their frames are already rotated.

Relative geometry uses `UnitRect` (0…1, top-left origin) inside a display's visible frame.
`WindowGeometry.frame(for:in:gap:margin:)` converts a unit rect to points, applying the
edge margin at the display boundary and half the gap on inner edges, and pixel-aligns the
result. The layout editor, glyphs, snap previews, rules and layouts all use this function.

## 2. Data flow

```
 hotkey ─┐
 popover ├─▶ CommandExecutor.perform(TilerCommand)
 palette ┤         │ resolves target window (WindowManager.focusedWindow / captured target)
 snapmode┘         │ classifies it (WindowClassifier) → notice if unmanageable
                   │ resolves display (DisplayGraph)
                   │ computes frame (SnapRegion.unitRect → WindowGeometry)
                   ▼
            WindowManager.apply(frame, to: window)  ── records WindowHistory (undo)
                   │ (fixed-size windows are centered in the zone, move-only)
                   ▼
            WindowMover (AX: size → position → size, AXEnhancedUserInterface off/on)

 mouse down/drag/up (global monitors, only while dragging)
            ▼
 DragSnapController → SnapEngine.candidate(cursor, display, config)
            → SmartSnapAdvisor.refine(…, neighbours) → SnapPreviewWindow
            → on mouse up: CommandExecutor.apply(candidate)

 NSWorkspace didLaunchApplication ─▶ AppRuleEngine ─▶ AXObserver(window created)
            → AppRuleMatcher.firstMatch → CommandExecutor.place(window, rule)
```

## 3. Modules in detail

### Accessibility
- `AccessibilityManager` (`@Observable`, main actor): `PermissionState` (`.unknown`,
  `.denied`, `.granted`), `requestPrompt()`, `openSystemSettings()` (deep link to Privacy &
  Security › Accessibility).
- `PermissionMonitor`: re-checks on the distributed notification
  `com.apple.accessibility.api` and on app activation, and every command re-checks
  live before it runs. macOS gives no reliable callback when access is *granted*, so
  while access is missing (and only then) it also re-checks every 1.5 s. That loop
  stops the moment access is granted; with access granted, Tiler runs no timers.
- When permission is lost: `CommandExecutor`, drag monitors, rule engine stop immediately;
  configuration is untouched; status badge + notice appear; everything resumes on re-grant.

### WindowEngine
- `WindowRef`: wraps `AXUIElement`; `Hashable` through `CFEqual`/`CFHash`, so history and
  parked-window maps key on the real window.
- `WindowSnapshotReader`: reads role, subrole, minimized, fullscreen, settable flags, frame,
  pid, bundle id into a `WindowSnapshot` (value type) for `WindowClassifier`.
- `WindowMover`: sets size, position, size (works around apps that clamp to the current
  display), temporarily disables `AXEnhancedUserInterface`, falls back to *move-only* for
  fixed-size windows. Global AX messaging timeout keeps hung apps from blocking the UI.
- `WindowResolver`: focused window, windows of an app, visible windows of a display
  (z-ordered via `CGWindowListCopyWindowInfo` bounds + pid — no titles, no pixels).
- `WindowObserver`: per-app `AXObserver` for `kAXWindowCreatedNotification`, created on
  demand and torn down when the app quits.

### DisplayEngine
- `DisplayManager` builds `[DisplayDescriptor]` from `NSScreen` + CoreGraphics (UUID for
  persistence, rotation, scale, name) and rebuilds on
  `NSApplication.didChangeScreenParametersNotification` (debounced 250 ms). On change it
  invalidates caches, diffs added/removed display UUIDs and hands them to the parked-window
  restorer. Layout definitions are never modified by display changes.

### SnapEngine
- `SnapEngine.candidate` is pure: cursor + display visible frame + `SnapConfiguration`
  (activation distance, corner size, top/bottom edge behavior, which zones are enabled) →
  `SnapCandidate` (region, unit rect, target frame) or nil.
- `SmartSnapAdvisor` only refines an **edge half** when a neighbour window spans the full
  height and touches the opposite edge: it suggests the exact complement (e.g. 60/40).
  It never moves other windows.
- `DragSnapController` installs global monitors for `leftMouseDown/Dragged/Up` only —
  never mouse-moved. On the first drag event it hit-tests the window once.
  `DragIntent.isEdgeGrab` (pure, tested) rejects presses on the resize border. After an
  interior grab, any frame change confirms a *window move*, including un-tiling, where
  macOS restores the pre-tile size first. It stops checking after 320 pt of cursor
  travel without movement, so text-selection drags cost only a bounded number of AX
  reads.
- macOS 15+ native edge tiling competes with drag-to-snap. `NativeTiling` reads the
  `com.apple.WindowManager` setting (read-only) and Tiler warns the user. A single
  settle check 450 ms after a drop re-applies Tiler's frame if macOS moved the window.
  A window inside macOS's own tile animation keeps macOS's frame.
- `SnapPreviewWindow`: borderless, non-activating, click-through `NSPanel` at
  `.floating + 1` level hosting `NSGlassEffectView` with a faint accent tint and a 1 pt
  contrast stroke; opaque outline when Reduce Transparency is on; no animation when
  Reduce Motion is on.

### LayoutEngine
- `Layout`: `id`, `name`, `symbol`, `display: DisplayTarget`, `regions: [LayoutRegion]`,
  `isFavorite`. `LayoutRegion`: `unitRect`, optional `WindowAssignment` (bundle id, app
  name, optional title match, launch-if-needed, minimum size) and optional display override.
- `LayoutEditing`: pure add / split / merge (only when two regions form a rectangle) /
  resize (clamped, grid snapped) / delete / move / `moveSharedEdge` (splitter-style: the
  regions across the edge follow) / `nudge` (the canvas's arrow keys). The editor keeps
  undo as whole-layout snapshots in the window's `UndoManager`, so every edit is one
  named Undo step and Redo walks back the same way.
- `LayoutPlanner`: pure; given a layout, displays and candidate windows → placements.
- `LayoutRunner` (app): applies plans in row order; launches missing apps when requested and
  waits for their first window via `WindowObserver` with a one-shot timeout.
- `LayoutCapture` (app): converts visible windows of a display into a new layout.

### Profiles & rules
- `Profile` bundles `appRules`, `shortcuts`, `behavior` and an optional default layout.
  Layouts are a shared library. Switching profile re-registers hotkeys and reconfigures the
  drag engine.
- `AppRuleMatcher`: pure, top-to-bottom, first enabled match wins (bundle id + optional
  title match: contains / prefix / exact). Rules for apps that are not running report
  **Waiting for application**; they are never deleted automatically.

### Shortcuts
- `HotKeyCenter`: Carbon `RegisterEventHotKey` (the supported global hotkey API; does not
  need Accessibility, does not poll). Registration errors surface as conflicts.
- `ShortcutConflictDetector` (pure): duplicates inside the profile and collisions with
  system-reserved chords (from `CopySymbolicHotKeys`). System chords are refused, never
  overwritten.

### Commands
`TilerCommand` is the single command vocabulary. Hotkeys, popover buttons, palette rows,
snap mode, onboarding "test move" and settings buttons all call
`CommandExecutor.perform(_:)`. `CommandCatalog` provides titles, symbols, glyphs and
categories for UI and search from one table.

### Persistence
`TilerConfiguration` (schema-versioned `Codable`) holds layouts, profiles, the active
profile, appearance, onboarding and diagnostics flags. `FileConfigurationStore` writes
`~/Library/Application Support/Tiler/configuration.json` atomically; `SettingsStore`
debounces saves (400 ms) and exposes `@Observable` state to SwiftUI.
`ConfigurationMigrator` upgrades older schema versions and falls back to defaults (after
backing up the unreadable file) instead of crashing. Export/Import use the same format.

### Robustness details

These were informed by Rectangle's approaches and reimplemented here, as pure,
unit-tested logic where possible:
- **Placement that refuses its size:**
  - Fixed-size windows are placed with `WindowGeometry.aligned`: pinned to each
    display edge their zone touches, and centered on axes where the zone touches
    neither or both.
  - Resizable windows that clamp their size (minimum sizes, character cells) are
    realigned the same way after one extra write.
- **History:** `WindowHistory.recapture` makes Restore return to the frame the user
  last set by hand, not only the pre-Tiler frame.
- **Cycling:** `RepeatCycle` steps ½ → ⅔ → ⅓. It fires only when the window is still at
  the frame recorded in its `PlacementRecord` (region, zone, step).
- **Drag intent:**
  - `DragIntent.isEdgeGrab` is judged at the mouse-down point.
  - `DragIntent.isResize` treats a frame change as a resize when size changed and at
    least two edges stayed put.
  - Everything else is a move, including macOS un-tiling.
- **Unsnap restore:** when a move is confirmed on a window still at its Tiler frame,
  `WindowManager.restoreSizeForUnsnap` restores the earlier size via
  `WindowGeometry.unsnapped`, keeping the window under the cursor.
- **Ignored apps:**
  - `BehaviorSettings.ignoredBundleIDs` together with `RuntimeState.frontmostBundleID`
    drive `AppEnvironment.reconcile()`. While an ignored app is frontmost, hotkeys are
    re-registered with only Pause, the Palette, the Menu and Settings, and drag-to-snap
    is off.
  - `KnownApps.dragSnapIncompatible` apps are never drag-snapped.
- **Shortcuts:**
  - One recorder records at a time (`HotKeyCenter.recordingOwner`).
  - Hotkeys are dropped while the login session is inactive and re-registered when it
    becomes active again.
  - Failed chords retry when any app quits.
- **Explicit vs automatic:** `WindowClassifier.classify(_:explicit:)` lets keyboard,
  menu, palette and Snap Mode commands move dialogs and panels. Rules, layouts and drag
  detection stay strict.

## 4. State separation

| State | Owner | Persistence |
|---|---|---|
| Persistent configuration | `SettingsStore` | JSON file |
| Permission | `AccessibilityManager` | none (queried) |
| Displays | `DisplayManager` | none (rebuilt) |
| Runtime (paused, pause-until, last command, current window summary) | `RuntimeState` | none |
| Window history / parked windows | `WindowManager` | memory, bounded |
| Notices | `NoticeCenter` | memory |
| UI selection, editor drafts | SwiftUI `@State` | none |

## 5. Concurrency

Everything touching AppKit, AX or Carbon is `@MainActor` — AX callbacks and Carbon hotkeys
are delivered on the main run loop. Pure TilerKit types are `Sendable` values. No
feedback loops: Tiler observes window *creation* only, never move/resize notifications,
so its own writes cannot re-trigger it; app rules also skip apps a layout is currently
launching (`RuntimeState.layoutManagedPIDs`). Commands are serialized on the main actor, so
there are no duplicate or interleaved placements. Timed work (debounces, pause timer,
launch timeouts) uses cancellable `Task`s that are cancelled when superseded.

## 6. Performance budget

- Idle: no timers, no polling, no mouse-moved monitors. Only Carbon hotkeys, workspace and
  distributed notifications are registered. The one exception is a lightweight
  permission re-check every 1.5 s. It runs only while Accessibility access is missing
  and stops once access is granted.
- While dragging: one AX position read to confirm a window move, then pure geometry per
  drag event; the preview window is reused, not recreated.
- Popover: its SwiftUI view reads already-computed `@Observable` state; opening it runs no
  AX queries except resolving the current window name (one call).

## 7. Distribution

UI, window management, persistence, permissions and distribution are separate. Tiler uses
Accessibility, which the Mac App Store sandbox does not allow for controlling other apps'
windows, so the primary channel is Developer ID + notarization. An update mechanism (e.g.
Sparkle) would be added as a separate `Updater` module behind a protocol; nothing in the
engine depends on it. Launch at login uses `SMAppService.mainApp`.
