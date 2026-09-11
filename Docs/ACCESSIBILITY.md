# Tiler Accessibility

Tiler moves windows for people who use a mouse, a trackpad, the keyboard only, or
assistive technology. This document records how each surface supports that, and how to
check it.

## Principles

- **Everything works from the keyboard.** Every window action is a `TilerCommand`, and
  every command can be bound to a shortcut, run from the Command Palette (⌃⌥/) or placed
  with Snap Mode (⌃⌥Space). The mouse is never required.
- **Nothing depends on color alone.** Status uses a symbol plus text ("Paused",
  "Accessibility Required"); selected regions use a thicker border as well as the accent
  tint; rule status uses a label.
- **System settings win.** Tiler reads Reduce Motion, Reduce Transparency, Increase
  Contrast and the Accent Color from macOS and adapts. Its own Motion setting can only
  reduce motion further.

## Surfaces

| Surface | Keyboard | VoiceOver | Visual adaptations |
|---|---|---|---|
| Menu bar item | Opens with a click or by shortcut (Open Tiler Menu). Right-click menu for Settings, Pause, Quit | Label "Tiler", value = status | Uses `appearsDisabled` while paused |
| Popover | Tab through the controls; ⌘, opens Settings; ⌘Q quits | Quick actions are labelled with the full action name and read their shortcut as a hint | Liquid Glass buttons inside a `GlassEffectContainer` |
| Settings | Standard sidebar/list/form navigation; search field | Native controls; the shortcut recorder reads "Shortcut for Left Half, Control Option Left Arrow" | Grouped forms, Dynamic Type |
| Shortcut recorder | Space or click to record, Esc cancels, Delete clears | Announces the recording state; conflicts use a standard alert | Error text is shown next to the control, not only as color |
| Layout editor | On the focused canvas: arrows move the selected region (⇧ = 10 % steps), ⌥-arrows resize it, ⇥ / ⇧⇥ walk the regions (past the last one focus moves on), ⌫ deletes, Esc deselects; ⌘Z / ⇧⌘Z undo and redo every edit. The inspector also edits name, app, display and X/Y/Width/Height, and rows reorder with buttons | Regions are elements: "Region 2, Terminal", value "Right 40%" | The selected region gets a 2 pt accent border plus handles |
| Snap preview | — | Announces "Snap to Left Half" when the target changes | Reduce Transparency → opaque outline; Increase Contrast → 3 pt border; Reduce Motion → no animation |
| Snap Mode | 1–9, arrows, ⏎, ⇥, Esc | Zones are labelled "Zone 1, Left Half" | Stronger dimming with Increase Contrast |
| Command palette | Type to filter, ↑↓, ⏎, Esc | Search field and rows are labelled | — |
| Toasts | — | Every toast is also posted as a VoiceOver announcement | Glass capsule, readable system font |
| Onboarding | Default-button (⏎) on every step; "Set Up Later" to skip | Step indicator reads "Step 3 of 6" | Transitions are removed with Reduce Motion |

## Verifying

1. **VoiceOver** (⌘F5): open the popover and Settings, and confirm every control is
   announced with a meaningful name. Record a shortcut, then drag a window to an edge
   and listen for "Snap to Left Half".
2. **Keyboard only**: turn on System Settings › Keyboard › Keyboard navigation, then
   complete onboarding, create a layout from a preset, change one region's app and
   width, bind a shortcut, and place a window with Snap Mode.
3. **Reduce Motion / Reduce Transparency / Increase Contrast** (System Settings ›
   Accessibility › Display): drag a window to an edge. The preview should appear
   without animation, as an outline, and with a thicker border.
4. **Larger text**: raise the system text size and confirm Settings rows wrap instead
   of clipping.
5. **Diagnostics**: About › Developer › Show diagnostics overlay shows exactly which
   zone and frame the engine computed.

## Known limitations

- On the layout canvas, ⌥-arrows resize by moving the region's right or bottom edge.
  Moving its left or top edge from the keyboard takes the inspector's X / Y fields.
- Global shortcuts use the Carbon hotkey API, which reports Tiler's own conflicts and
  macOS-reserved chords but cannot name *which* other app owns a chord.
