# Frontend Mapping — `Tiler - macOS window manager.dc.html` → native Tiler

> The original design canvas isn't in this repository, because it needs the design
> tool's runtime to render. This document records how each part of that design maps
> to the native app.

The HTML file is a **design canvas** (three design "turns", 16 artboards) rendered with
CSS `backdrop-filter` glass over painted gradient wallpapers. It is the product and visual
specification. Nothing in it is ported as markup or CSS: every surface below is rebuilt with
SwiftUI/AppKit, system materials (`glassEffect`, `NSGlassEffectView`, `NSPopover`), semantic
colors and the user's accent color.

Legend for **Status**: ✅ implemented natively · ↔ adapted (behavior kept, form changed) ·
✂︎ intentionally dropped (reason given).

---

## 1. Global observations

| Frontend pattern | Native decision |
|---|---|
| Painted radial-gradient "wallpaper" behind every card | ✂︎ Dropped. The real desktop shows through real materials. |
| `backdrop-filter: blur(34px) saturate(180%)` cards | ↔ `NSWindow` + system backgrounds; Liquid Glass only for floating/transient surfaces (popover, snap preview, snap-mode HUD, palette). |
| Hard-coded `oklch(0.64 0.17 256)` blue gradients on primary buttons & selected rows | ↔ `.buttonStyle(.glassProminent)` / `.borderedProminent`, `Color.accentColor`, list selection — follows the user's Accent Color. |
| Hand-drawn traffic lights | ✂︎ Real window chrome. |
| Green toggle tracks | ↔ `Toggle` (`.switch`) — tinted by system accent. |
| Hand-drawn keycaps | ↔ `KeyCap` component using `.quaternary` fill + system font; VoiceOver reads spoken key names. |
| Tiny 26×18 "mini-display" glyphs showing a filled region | ✅ `LayoutGlyph` — drawn from the **same `UnitRect` geometry** the engine uses (never separate fake geometry). |
| Uppercase tracked 10.5px section labels | ↔ `Section` headers in grouped `Form`s (native size, Dynamic Type aware). |
| 10–11px secondary text | ↔ `.callout` / `.footnote` minimum; no text below system caption size. |
| Mono-spaced shortcut hints | ↔ `KeyCap` / system font; monospace only for diagnostics. |
| "Scenes" (multi-app arrangements) | ↔ Named **Layouts** (spec §17). |
| "Layouts" page = list of 28 window actions | ↔ **Shortcuts** page + command catalog. |
| "Snap Zones" set per display | ↔ A Layout's **regions** double as snap zones for Snap Mode. One geometry model. |

---

## 2. Screen-by-screen inventory

### 1a · Settings · Layouts & shortcuts
- **Components:** sidebar (General, Snap Zones, Scenes, Displays, Layouts), status card
  "Snap engine — Accessibility access granted · 3 displays mapped", header with subtitle
  "28 actions · hold a chord and steer with arrows", buttons *Suggest layout*, *Import…*,
  two columns of grouped actions (Halves & center, Quarters, Sixths, Size & restore, Thirds,
  Displays & spaces), each row = glyph + name + keycaps or dashed **Record** chip.
- **Native:** `SettingsWindow` → `NavigationSplitView` with sidebar sections from spec §29.
  Actions list → **Shortcuts** page (`ShortcutsPage`): grouped `Form` sections, `LayoutGlyph`,
  `ShortcutRecorderField` per row; rows without a binding show a "Record Shortcut" control.
  Sidebar status card → `EngineStatusCard` at the sidebar foot (permission + display count, live).
- *Suggest layout* ↔ **Smart Snap** (behavior) + "Arrange Visible Windows" in the Layouts page
  (uses the layout planner on currently visible windows). *Import…* → Export/Import in About.
- **Status:** ✅ (Move to Next Space ✂︎ — no public API for moving windows between Spaces.)

### 1b · Snap zones editor
- **Components:** display segmented picker (Built-in / Studio Display / Ultrawide), dotted
  grid canvas, labelled zones with shortcut, dashed "drag to add zone" ghost, preset cards
  (Golden thirds 62/38, Pillar 22/56/22, Ultrawide four), gap/edge margin/corner radius, *Save set*.
- **Native:** `LayoutEditorView` — interactive display-proportioned canvas; regions can be
  added, selected, resized by edge handles (snapping to a configurable grid; the
  neighbour across the edge follows), split horizontally/vertically, merged with an
  adjacent region, deleted, and assigned an app. Arrow keys move / ⌥-resize the selected
  region, and every edit is undoable with ⌘Z / ⇧⌘Z.
  Display picker = `Picker(.segmented)` over live displays; aspect ratio follows the
  real display. Presets → `LayoutPresets` (spec §19 set + Golden Thirds, Pillar, Ultrawide Four).
  Gap / edge margin → Behavior (stepper, pt). "Corner radius · Match system" ✂︎ (macOS owns
  window corner radii). *Save set* → auto-persist with explicit Save for new layouts.
- **Status:** ✅

### 1c · Drag-to-snap · on-desktop HUD
- **Components:** accent-tinted preview rect with a chip "Left 58% · 1114 × 1053", dragged
  window, bottom HUD with 8 zone thumbnails and hints (arrows pick zone, ⇥ cycles sets,
  ⏎ commits, ⌥ keeps neighbours).
- **Native:** `DragSnapController` (global mouse monitors, only active while the left button is
  down) + `SnapPreviewWindow` (borderless non-activating `NSPanel` hosting `NSGlassEffectView`,
  subtle accent tint, 1pt contrast stroke, optional size chip). Reduce Transparency → opaque
  outline; Reduce Motion → no frame animation. The keyboard-driven HUD is **Snap Mode** (3d).
- **Status:** ✅ (drag HUD thumbnails ↔ folded into Snap Mode to keep the drag uncluttered.)

### 1d · Menu bar panel
- **Components:** "Snap “Canvas”" header with display name, 8 quick zone buttons, Scenes list
  with shortcuts, tail: Snap mode ⌃⌥Space, Undo last snap ⌘Z, Pause on this display, Settings… ⌘,.
- **Native:** `NSStatusItem` + `NSPopover` (system Liquid Glass) hosting `MenuBarView`.
  Header: app + status badge (Active / Paused / Accessibility Required / No Displays / Error).
  "Current Window" (app name + display). `GlassEffectContainer` grid of quick actions
  (spec §7 list), favorite layouts, Previous/Next layout, footer (Settings, Shortcuts,
  Pause ▾ with "for 1 hour", Quit).
- **Status:** ✅

### 1e · Scenes & General
- **Components:** Behaviour toggles (Highlight zones while dragging — 120ms delay; Snap by
  dragging to screen edges; Green-button menu; Follow Focus modes; Ignore full-screen apps;
  Restore layout when display reconnects), steppers (Gap 8pt, Margin 12pt, Snap animation
  "Snappy"), Configuration file Export… with local-only note.
- **Native:** **Behavior** page `Form(.grouped)`; **Appearance** page for animation style.
  Export/Import in **About** via `NSSavePanel`/`NSOpenPanel` (JSON).
- *Green-button menu* ✂︎ (deferred): requires a continuous global mouse-move monitor plus AX
  hit-testing on every move, which conflicts with the near-zero-idle-CPU requirement (§34).
  Its zone grid lives in the menu bar popover and Snap Mode instead.
- *Follow Focus modes* ✂︎: no public API exposes which Focus is active.
- **Status:** ✅ (two toggles dropped with reasons above.)

### 2a · Onboarding & permissions
- **Components:** app icon, "Three permissions and you're tiling", "Tiler never sees window
  contents — only their frames.", steps: Accessibility, Screen Recording, Login item,
  Automation, *Finish setup*, *Import settings…*.
- **Native:** `OnboardingView` six-step flow from spec §10/§62: Welcome → Why access →
  Open Accessibility Settings → auto-detect → test window movement → You're ready + 3-card
  tutorial (Drag / Shortcut / Layout). Login item is an optional toggle on the final step
  (off by default, spec §61).
- *Screen Recording* ✂︎ and *Automation* ✂︎: not needed. Tiler reads window frames via
  Accessibility and owner/z-order via `CGWindowList` bounds (no titles, no pixels). Spec §9:
  "Do not request unrelated permissions."
- **Status:** ✅

### 2b · Command palette
- **Components:** search field "left 58", context "Canvas — Draft", rows (glyph, name, kind
  chip Layout/Scene/Display/Action, key), footer hints (↑↓ ⏎ ⌘⏎ ⌘K anywhere).
- **Native:** `CommandPaletteWindow` — floating glass panel with `TextField`, fuzzy matching
  (`CommandSearch`), keyboard navigation, kind labels, shortcut display. Default shortcut
  ⌃⌥/ (⌘K is taken by most apps — native behavior wins). ⌘⏎ "apply to all windows" ✂︎.
- **Status:** ✅

### 2c · Zoom-button hover menu
- ✂︎ Deferred — see 1e *Green-button menu*.

### 2d · Displays & per-screen sets
- **Components:** arrangement canvas with named displays, resolution, "main", "rotated",
  per-display zone set chip; toggles: Mirror zone set across displays, Remember windows per
  display, Wrap around at the last display.
- **Native:** `DisplaysPage` — `DisplayArrangementView` draws the **real** arrangement from
  `DisplayDescriptor`s (canonical coordinates, negative origins supported), with name,
  point size, scale (Retina ×2), rotation, main badge. Rows: Pause Tiler on this display,
  Wrap around, Restore windows when a display reconnects. "Drag a screen to reorder" ✂︎ —
  arrangement belongs to System Settings › Displays (native behavior wins); a button opens it.
  Mirror zone set ↔ layouts target `Main`, `Active`, `Secondary` or a specific display.
- Empty state: "Connect another display to configure multi-display layouts."
- **Status:** ✅

### 2e · Per-app rules & automation
- **Components:** table App / When / Do this, *New rule*, note "Rules run top to bottom;
  the first match wins. Hold ⌥ while opening an app to skip its rule once."
- **Native:** **Apps** page: rule list (enable toggle, app icon, trigger, action glyph, display,
  status incl. **Waiting for application**), reorderable, detail sheet with app picker
  (`NSOpenPanel` on /Applications or running apps), optional title match, trigger
  (On launch / Every new window), action (Region, Layout, Custom frame), display target.
  First match wins; ⌥-held-at-launch skip ✅.
- Triggers "When Focus = Triage" / "On screen share" ✂︎ — no public API.
- **Status:** ✅

### 2f · Shortcut recorder · conflict
- **Components:** "Record shortcut — Center Two Thirds", "Press the chord you want. Esc
  cancels.", key display, warning "⌃⌥R is already used by Last Two Thirds. Assigning it here
  will clear the other shortcut.", Cancel / Reassign.
- **Native:** `ShortcutRecorderField` (focusable, VoiceOver-labelled) capturing chords with a
  local `NSEvent` monitor; conflicts: internal (offers **Reassign**), system-reserved via
  `CopySymbolicHotKeys` (refused, never overwritten), and registration failure from
  `RegisterEventHotKey` (another app owns it). Requires at least one of ⌃⌥⌘ (or F-keys).
- **Status:** ✅

### 3a · Scene editor
- **Components:** scene list (+ New scene), title, "3 windows · Studio Display · ⌃⌥1",
  *Capture windows*, *Run scene*, spatial preview with app slots, ordered rows (app, zone,
  display, drag handle), note "a scene launches missing apps first".
- **Native:** **Layouts** page: list (reorder, duplicate, rename, delete, favorite) + editor;
  **Capture Windows** (reads visible standard windows on a display into regions with app
  assignments), **Apply Layout** (launches missing apps when the region opts in, waits for
  their first window via `AXObserver`, no polling). Row order = stacking order on apply.
- **Status:** ✅

### 3b · Light Mode glass
- **Native:** every surface uses semantic colors; verified in Light, Dark, Increase Contrast,
  Reduce Transparency. No separate "light" design is needed. ✅

### 3c · Failure & empty states
| Frontend state | Native |
|---|---|
| "Accessibility access was revoked" + Open Privacy & Security | ✅ `NoticeCenter` + status badge; engine halts, resumes automatically on re-grant (no restart). |
| "“Ledger” won't resize" + Always move only | ✅ Non-resizable windows are moved and centered in the zone; notice explains. |
| "Portrait 27″ disconnected · 4 windows were parked" + Restore now | ✅ Tiler remembers the display for windows **it** placed; restores on reconnect (auto or "Restore Now"). |
| "No scenes yet" | ✅ "Create your first layout." `ContentUnavailableView`. |
| Missing in frontend (added) | No active window · Window cannot move · Display configuration changed · Shortcut in use · No app rules · No secondary display · Fullscreen/minimized window ignored. |
| Missing in frontend (added) | **macOS window tiling is also on**: macOS 15+ tiles windows dragged to screen edges by default, and a window macOS has tiled keeps macOS's frame. Tiler reads the setting, posts a notice and shows a Behavior warning with *Open Desktop & Dock Settings*. It never edits another app's preferences. |

### 3d · Full-screen snap mode
- **Components:** dimmed screen, zone grid with numbers & labels, highlighted choice,
  bottom HUD "Snapping Canvas — Draft · 1–9 pick zone · ⇥ next window · ⌥ split zone · esc exit".
- **Native:** `SnapModeController` — per-display panel over the active display showing the
  zones of the chosen layout (or the built-in Halves/Quarters set) with numbers; 1–9 or
  arrows + ⏎ commits, ⇥ cycles zone sets, Esc exits. Target window captured before
  activation. Glass HUD. ⌥ split zone ✂︎ (use the layout editor).
- **Status:** ✅

### 3e · Menu bar micro-states
- Active ("Snapping on · Built-in"), Paused ("Resumes in 24 min", Pause for 1 hour ⌃⌥P),
  "This display off".
- **Native:** status badge + subtitle in the popover; status item `appearsDisabled` while
  paused; timed pause via a single one-shot timer (no polling); per-display exclusion. ✅

---

## 3. Interactions inventory

| Interaction | Surface | Native implementation |
|---|---|---|
| Drag window to edge / corner → preview → release snaps | Desktop | `DragSnapController` + `SnapEngine` + `SnapPreviewWindow` |
| Keyboard chord → action | Global | Carbon `RegisterEventHotKey` → `CommandExecutor` |
| Record / reassign shortcut | Shortcuts | `ShortcutRecorderField` + `ShortcutConflictDetector` |
| Quick zone click | Popover | `CommandExecutor.perform(.snap(region))` on the previously frontmost window |
| Apply layout / next / previous | Popover, palette, shortcut | `LayoutRunner` |
| Capture windows into layout | Layouts | `LayoutCapture` |
| Edit regions (add/resize/split/merge/delete/assign) | Layout editor | `LayoutEditing` (pure) + `LayoutEditorView` |
| Per-app rule on launch | Background | `AppRuleEngine` (`NSWorkspace` launch notifications + `AXObserver`) |
| Pause / pause 1 hour / pause on display | Popover, shortcut | `RuntimeState` |
| Undo last tiling / restore | Shortcut, popover | `WindowHistory` (bounded) |
| Settings search | Settings | `.searchable` + `SettingsSearchIndex` |
| Export / import configuration | About | JSON via panels |
| Switch profile | Profiles, popover | `ProfileManager` — swaps rules, shortcuts, behavior |

## 4. States inventory (including ones the frontend omits)

Permission: unknown · not granted · granted · revoked-while-running.
Engine: active · paused (indefinite / until time) · display excluded · no displays · error.
Window: none focused · manageable · not resizable · not movable · fullscreen · minimized ·
sheet/dialog/panel (ignored).
Displays: single · multiple · connected · disconnected (parked windows) · rearranged.
Layouts: none · presets only · custom · app missing ("Waiting for application").
Rules: none · enabled · disabled · waiting for app · app not installed.
Shortcuts: unbound · bound · internal conflict · system conflict · registration failed.

## 5. Features implied by the design (and where they landed)

Drag snapping, corner snapping, thirds/quarters/sixths, center, almost maximize,
larger/smaller, restore, undo, next/previous display, wrap-around, layouts with app
assignments, capture, launch missing apps, per-app rules, per-display exclusion, pause
timers, command palette, snap mode, diagnostics, export/import, onboarding with test move,
profiles (spec §20; not in the frontend) — all implemented. Dropped items are listed inline
above with the platform reason.
