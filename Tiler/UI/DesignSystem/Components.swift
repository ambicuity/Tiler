import AppKit
import SwiftUI
import TilerKit

/// Keycaps for a shortcut, labelled for VoiceOver with spoken key names.
struct KeyCapsView: View {
    let combo: KeyCombo
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 2 : 3) {
            ForEach(Array(combo.keycaps(keyName: KeyNames.name).enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(compact ? .caption : .callout)
                    .padding(.horizontal, compact ? 3 : 5)
                    .frame(minWidth: compact ? 16 : 20, minHeight: compact ? 16 : 20)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(combo.spokenDescription())
    }
}

/// The overall engine state shown in the menu bar, popover and sidebar.
enum EngineStatus: Equatable {
    case active
    case paused(until: Date?)
    case accessibilityRequired
    case noDisplays
    case error(String)

    var title: String {
        switch self {
        case .active: "Active"
        case .paused: "Paused"
        case .accessibilityRequired: "Accessibility Required"
        case .noDisplays: "No Displays"
        case .error: "Error"
        }
    }

    var detail: String {
        switch self {
        case .active: "Window management active"
        case let .paused(until):
            if let until { "Resumes \(until.formatted(.relative(presentation: .named)))" } else { "Snapping and shortcuts are off" }
        case .accessibilityRequired: "Give Tiler permission to arrange windows"
        case .noDisplays: "No displays are available"
        case let .error(message): message
        }
    }

    var symbol: String {
        switch self {
        case .active: "checkmark.circle.fill"
        case .paused: "pause.circle.fill"
        case .accessibilityRequired: "lock.shield"
        case .noDisplays: "display"
        case .error: "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .active: .green
        case .paused: .orange
        case .accessibilityRequired, .error: .red
        case .noDisplays: .secondary
        }
    }
}

/// Status chip: symbol + text, never color alone.
struct StatusBadge: View {
    let status: EngineStatus

    var body: some View {
        Label(status.title, systemImage: status.symbol)
            .font(.callout.weight(.medium))
            .foregroundStyle(status.tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(status.tint.opacity(0.14), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Status: \(status.title)")
    }
}

/// The Tiler mark: three tiles on an accent-colored rounded square.
struct TilerMark: View {
    var size: CGFloat = 32

    var body: some View {
        let pad = size * 0.18, gap = size * 0.07, radius = size * 0.08
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(Color.accentColor.gradient)
            .overlay {
                HStack(spacing: gap) {
                    RoundedRectangle(cornerRadius: radius).fill(.white)
                    VStack(spacing: gap) {
                        RoundedRectangle(cornerRadius: radius).fill(.white.opacity(0.85))
                        RoundedRectangle(cornerRadius: radius).fill(.white.opacity(0.6))
                    }
                }
                .padding(pad)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// An app's icon from its bundle identifier, cached.
@MainActor
enum AppIconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleIdentifier: String) -> NSImage {
        if let cached = cache[bundleIdentifier] { return cached }
        let image: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            image = NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))
        } else {
            image = NSWorkspace.shared.icon(for: .application)
        }
        cache[bundleIdentifier] = image
        return image
    }
}

struct AppIconView: View {
    let bundleIdentifier: String
    var size: CGFloat = 20

    var body: some View {
        Image(nsImage: AppIconCache.icon(for: bundleIdentifier))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Explains the Accessibility requirement with one clear action.
struct PermissionCallout: View {
    @Environment(AppEnvironment.self) private var env
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Give Tiler permission to arrange windows.", systemImage: "lock.shield")
                .font(.headline)
            if !compact {
                Text("Tiler uses Accessibility access only to find and reposition windows. It never reads what's inside them and needs no network access.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if env.accessibility.suggestsReAdding {
                Text(AccessibilityManager.reAddHint)
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Open Accessibility Settings") {
                env.accessibility.requestPermission()
                env.accessibility.openSystemSettings()
            }
            .buttonStyle(.glassProminent)
            .accessibilityHint("Opens System Settings. Tiler notices the change automatically.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: TilerMetrics.radiusM, style: .continuous))
    }
}

/// A notice with its action and a dismiss button.
struct NoticeRow: View {
    @Environment(AppEnvironment.self) private var env
    let notice: NoticeCenter.Notice

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: notice.kind.symbol)
                .foregroundStyle(notice.kind == .error ? .red : (notice.kind == .warning ? .orange : .secondary))
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.title).font(.callout.weight(.semibold))
                Text(notice.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let action = notice.action {
                    Button(action.title) { env.performNoticeAction(action) }
                        .buttonStyle(.link)
                }
            }
            Spacer(minLength: 0)
            Button {
                env.notices.dismiss(notice.id)
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Dismiss")
        }
        .accessibilityElement(children: .contain)
    }
}

/// A row that highlights on hover, used in the popover's lists.
struct HoverRow<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: Content
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .background(isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
