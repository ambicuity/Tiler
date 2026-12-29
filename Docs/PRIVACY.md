# Tiler Privacy

Tiler is a local utility. Its core promise: **nothing about your windows leaves your Mac.**

## What Tiler does not do

- No network access. Tiler contains no networking code and makes no requests — no update
  checks, analytics, crash reporting or telemetry.
- No account, no sign-in, no cloud sync, no advertising, no tracking.
- No reading of window or document contents. Tiler never captures screen pixels and does
  not request Screen Recording, camera, microphone, location or contacts permissions. The
  App Store edition asks for Automation, only to run its own shortcut (see below).
- No shell commands, no local server, no web content, no JavaScript.

## The two editions

Tiler comes as a direct download from GitHub and as a Mac App Store edition. Neither
collects any data. They differ in how they move windows:

- **Direct download:** uses the macOS Accessibility permission.
- **Mac App Store edition:** runs in the App Sandbox and doesn't use Accessibility. It asks
  Apple's Shortcuts app to run the "Tiler" shortcut, which you add during setup. Each run
  receives the app's name, the window's number and its new position and size. This happens
  on your Mac. If you sync shortcuts with iCloud, Apple syncs the shortcut itself like any
  other. The edition never reads window titles.

## What Tiler reads, and why

This table describes the direct download. The App Store edition reads only the window
bounds, stacking order, owning app and display rows.

| Data | Source | Purpose | Kept |
|---|---|---|---|
| Window role, subrole, minimized/full-screen state, position and size | Accessibility API | Decide if a window can be arranged; move and resize it | In memory only |
| Which app owns a window (process id, bundle identifier, name) | `NSWorkspace`, Accessibility | Apply per-app rules and layouts | In memory only |
| On-screen window bounds and stacking order | `CGWindowListCopyWindowInfo` (bounds and owner only; titles are never requested) | Capture layouts, Smart Snap, stacking order | In memory only |
| Window title | Accessibility, **only** when a rule or layout region has a title filter | Match that filter | Never stored, never logged |
| Display geometry and names | `NSScreen`, CoreGraphics | Multi-display placement | In memory; display UUIDs are saved in settings you create |

Undo history and "windows placed on a display" records are held in memory, capped
(40 undo steps, 200 placement records) and discarded when Tiler quits.

## What Tiler stores

One file: `~/Library/Application Support/Tiler/configuration.json` (in the App Store
edition, the same path inside `~/Library/Containers/engineer.riteshrana.tiler/Data`) containing your
layouts, profiles, app rules (app names and bundle identifiers you chose), shortcuts,
behavior and appearance preferences. It is written atomically, and it leaves your Mac
only if you use **Export…**.

If the file can't be read, Tiler renames it to `configuration-<date>.unreadable.json`
and starts with defaults. It never silently overwrites your data.

## Logging

Tiler uses Apple's unified logging under the subsystem `app.tiler.Tiler`. Logs never
contain window titles or window contents. They are stored by macOS on your Mac like any
other app's logs.

## Permissions summary

| Permission | Required | Why |
|---|---|---|
| Accessibility | Direct download only | To detect and reposition application windows |
| Automation (Shortcuts Events) | App Store edition only | To run the "Tiler" shortcut that moves windows |
| Login item | Optional, off by default | "Launch Tiler at login" (uses `SMAppService`) |

In the direct download, revoke Accessibility at any time in System Settings › Privacy & Security ›
Accessibility. Tiler stops arranging windows immediately, keeps your settings, and
resumes by itself if you grant access again.
