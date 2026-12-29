# Changelog

All notable changes to Tiler are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- A Mac App Store edition (`Scripts/build-appstore.sh`). It runs in the App Sandbox and moves
  windows through a companion shortcut in Apple's Shortcuts app instead of Accessibility.

### Fixed
- Undo and Restore keep their history when a window can't be moved, so you can try again.

## [1.0.1] - 2026-12-29

### Changed
- Releases are signed with a Developer ID certificate and notarized by Apple, so macOS opens
  them without a workaround. Coming from 1.0.0, macOS may ask for Accessibility access again,
  because the signature changed.

### Fixed
- Settings files that Tiler can't fully read, including files from a newer version, are
  copied aside before anything is saved. One unreadable layout, rule or shortcut no longer
  discards the others.
- Importing an unrelated JSON file is refused instead of resetting every setting.
- The menu bar no longer keeps showing an error after a failed save has recovered.
- Settings search results respond to mouse clicks, and open a layout or app rule when its
  page is already showing.
- Test Window Movement puts the window back exactly where it was.
- Developer ID builds get the secure timestamp that notarization requires.

## [1.0.0] - 2026-10-10: first public version (pre-release)

### Added
- Keyboard shortcuts that place the focused window in halves, corners, thirds and
  two-thirds, maximize or center it, move it to another display, and undo or restore
  its last placement. Pressing a shortcut again cycles through sizes.
- Drag to snap: drag a window to a screen edge or corner to see a live preview, then
  release to place it. Includes Smart Snap suggestions, portrait-display zones, and
  restoring the window's old size when you drag it back out.
- Snap Mode: pick a zone with the number keys or arrow keys.
- A Command Palette with fuzzy search over every action.
- Layouts: multi-app arrangements, with presets, capturing the windows currently on a
  display, and a visual editor. In the editor, regions follow the cursor, the
  neighbour across an edge resizes along with it, and arrow keys edit regions. Every
  edit can be undone.
- Per-app rules, profiles, and ignored apps. Apps that draw their own window dragging
  are never drag-snapped.
- Support for any number of displays: any arrangement, negative coordinates, portrait
  and stacked displays.
- A menu bar popover, onboarding, a Settings window using Liquid Glass, and a
  diagnostics overlay.
- Warnings when macOS edge tiling or another window manager could interfere.
- No network access, analytics or account. Settings stay in
  `~/Library/Application Support/Tiler/`.
