# Contributing to Tiler

Thanks for helping. Bug reports, fixes, tests and documentation are all welcome.

## Before you start

- For anything bigger than a small fix, open an issue first so we can agree on the
  approach before you spend time on it.
- Security problems go through a private report, not a public issue. See
  [SECURITY.md](SECURITY.md).
- Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Requirements

- macOS 26 or later
- The Swift 6.2 toolchain, from Xcode 26 or the Command Line Tools
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen), if you add or remove
  source files and want to regenerate `Tiler.xcodeproj` from `project.yml`

## Build and run

```sh
Scripts/build-app.sh      # builds and signs build/Tiler.app
open build/Tiler.app
```

macOS ties the Accessibility permission to the app's code signature. An ad-hoc signed
build looks like a new app after every rebuild, so you'd have to grant access again each
time. To avoid that, run `Scripts/setup-signing.sh` once. It creates a local,
self-signed "Tiler Local Signing" identity in your login keychain, and `build-app.sh`
uses it automatically.

## Tests

```sh
Scripts/test.sh                   # unit tests (Swift Testing); `swift test` also works with Xcode
Scripts/build-app.sh && swift Scripts/e2e.swift     # end-to-end, against real windows
```

- **Unit tests** cover the pure `TilerKit` module: geometry, snapping, layout
  editing and planning, rules, shortcuts, persistence. Please add or update tests with
  every behavior change. Write the failing test first when you can.
- **End-to-end tests** build a small fixture app and move only its windows. They send
  real keyboard and mouse events, so run them from a terminal that has Accessibility
  access, and don't use the mouse or keyboard while they run. `E2E_ONLY=editor` runs
  only the Settings layout-editor checks, and `E2E_ONLY=unsnap` only the unsnap checks.
- Run the end-to-end suite for any change to the window engine, drag snapping,
  shortcuts or the layout editor.

## Code guidelines

- **Architecture.** `TilerKit` is pure: no AppKit, no Accessibility and no side
  effects, so it's fully unit-testable. System calls live in the `Tiler` app target.
  [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md) explains the layers.
- **Concurrency.** Swift 6 language mode with strict concurrency. Please keep the
  build at zero warnings.
- **Style.** Prefer value types and functions that return new values over mutating in
  place. Match the naming and comment style of the code around your change.
- **Privacy is a hard rule.** Tiler makes no network requests and has no analytics.
  Window titles and app information never leave the Mac, and Tiler never writes other
  apps' preferences. See [Docs/PRIVACY.md](Docs/PRIVACY.md).
- **Accessibility.** New UI needs labels, keyboard access, and support for Reduce
  Motion and Increase Contrast. See [Docs/ACCESSIBILITY.md](Docs/ACCESSIBILITY.md).
- **Honest UI.** Don't ship controls that don't do anything. If a feature can't work
  in some situation, say so in the UI.

## Pull requests

1. Fork the repository and create a branch from `main`.
2. Keep each pull request focused on one change.
3. Use [Conventional Commits](https://www.conventionalcommits.org/) for commit
   messages: `feat:`, `fix:`, `docs:`, `test:`, `refactor:`, `chore:`.
4. Make sure `Scripts/test.sh` passes, and say in the pull request whether you ran the
   end-to-end suite.
5. Update the README or the docs when behavior changes.

By contributing, you agree that your contributions are licensed under the
[MIT License](LICENSE).
