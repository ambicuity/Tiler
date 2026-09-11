import AppKit
import SwiftUI
import TilerKit

/// The daily-use surface: status, current window, quick placements, favorite layouts.
struct MenuBarView: View {
    @Environment(AppEnvironment.self) private var env
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: TilerMetrics.spacingM) {
            header
            if env.accessibility.isGranted {
                currentWindow
                QuickActionGrid { command in runWindowCommand(command) }
                layouts
            } else {
                PermissionCallout(compact: true)
            }
            ForEach(env.notices.notices.filter { $0.id != NoticeCenter.Notice.accessibilityID }.prefix(2)) { notice in
                NoticeRow(notice: notice)
            }
            Divider()
            footer
        }
        .padding(TilerMetrics.spacingL)
        .frame(width: TilerMetrics.popoverWidth)
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 10) {
            TilerMark(size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text("Tiler").font(.headline)
                Text(env.status.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            StatusBadge(status: env.status)
        }
    }

    @ViewBuilder
    private var currentWindow: some View {
        if let window = env.currentWindow {
            HStack(spacing: 10) {
                if let bundle = window.bundleIdentifier {
                    AppIconView(bundleIdentifier: bundle, size: 24)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(window.appName).font(.callout.weight(.semibold)).lineLimit(1)
                    Text(window.problem ?? window.displayName ?? "")
                        .font(.caption)
                        .foregroundStyle(window.problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                        .lineLimit(2)
                }
                Spacer()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Current window: \(window.appName)")
        } else {
            Label("No movable window is currently active.", systemImage: "macwindow")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var layouts: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Layouts").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if env.settings.configuration.profiles.count > 1 {
                    profileMenu
                }
            }
            .padding(.bottom, 2)
            let favorites = env.settings.configuration.favoriteLayouts
            if favorites.isEmpty {
                Button("Create your first layout.") { openSettings(.layouts) }
                    .buttonStyle(.link)
            }
            ForEach(favorites.prefix(6)) { layout in
                HoverRow {
                    runWindowCommand(.applyLayout(layout.id))
                } content: {
                    HStack(spacing: 10) {
                        LayoutGlyph(layout: layout, emphasized: layout.id == env.runtime.currentLayoutID)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(layout.name).lineLimit(1)
                            Text(layout.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        if let combo = env.settings.activeProfile.combo(for: .applyLayout(layout.id)) {
                            KeyCapsView(combo: combo, compact: true)
                        }
                    }
                }
                .accessibilityLabel("Apply layout \(layout.name)")
            }
        }
    }

    private var profileMenu: some View {
        Menu {
            ForEach(env.settings.configuration.profiles) { profile in
                Button {
                    env.switchProfile(to: profile.id)
                } label: {
                    Label(profile.name, systemImage: profile.id == env.settings.configuration.activeProfileID ? "checkmark" : profile.symbol)
                }
            }
        } label: {
            Label(env.settings.activeProfile.name, systemImage: env.settings.activeProfile.symbol)
                .font(.caption)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Profile: \(env.settings.activeProfile.name)")
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button {
                openSettings(nil)
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)
            Button {
                openSettings(.shortcuts)
            } label: {
                Label("Shortcuts", systemImage: "keyboard")
            }
            Spacer()
            pauseControl
            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
            }
            .keyboardShortcut("q", modifiers: .command)
            .accessibilityLabel("Quit Tiler")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.body)
        .help("")
    }

    @ViewBuilder
    private var pauseControl: some View {
        if env.runtime.isPaused {
            Button {
                env.runtime.resume()
            } label: {
                Label("Resume Tiler", systemImage: "play.circle")
            }
            .help("Resume Tiler")
        } else {
            Menu {
                Button("Pause Tiler") { env.runtime.pause(for: nil) }
                Button("Pause for 1 Hour") { env.runtime.pause(for: 3600) }
                if let display = env.displays.displayUnderCursor {
                    let excluded = env.settings.behavior.isDisplayExcluded(display.uuid)
                    Button(excluded ? "Turn On for \(display.name)" : "Pause on \(display.name)") {
                        env.setDisplay(display, excluded: !excluded)
                    }
                }
                if let app = env.runtime.lastExternalApp, let bundle = app.bundleIdentifier {
                    let name = app.localizedName ?? bundle
                    let ignored = env.settings.behavior.isIgnored(bundle)
                    Divider()
                    Button(ignored ? "Stop Ignoring \(name)" : "Ignore \(name)") {
                        env.setApp(bundle, ignored: !ignored)
                    }
                }
            } label: {
                Label("Pause Tiler", systemImage: "pause.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Pause Tiler")
        }
    }

    // MARK: - Actions

    private func runWindowCommand(_ command: TilerCommand) {
        switch command {
        case .snapMode:
            close()
            env.runtime.reactivateLastExternalApp()
            env.perform(command)
        default:
            env.perform(command)
            close()
            env.runtime.reactivateLastExternalApp()
        }
    }

    private func openSettings(_ pane: SettingsPane?) {
        close()
        env.openSettings(pane)
    }
}
