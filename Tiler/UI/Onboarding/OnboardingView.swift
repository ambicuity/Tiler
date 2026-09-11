import SwiftUI
import TilerKit

/// First run: welcome → why → grant → test → ready → 3-concept tutorial. Under a minute,
/// skippable, and it notices the permission grant by itself.
struct OnboardingView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Step: Int, CaseIterable {
        case welcome, why, grant, test, ready, tutorial
    }

    @State private var step: Step = .welcome
    @State private var testMessage: String?
    @State private var isTesting = false

    var body: some View {
        VStack(spacing: 20) {
            Group {
                switch step {
                case .welcome: welcome
                case .why: why
                case .grant: grant
                case .test: test
                case .ready: ready
                case .tutorial: tutorial
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(reduceMotion ? .identity : .opacity)
            .id(step)

            footer
        }
        .padding(32)
        .frame(width: 580, height: 580)
        .onChange(of: env.accessibility.isGranted) { _, granted in
            if granted, step == .grant { go(.test) }
        }
    }

    // MARK: - Steps

    private var welcome: some View {
        VStack(spacing: 16) {
            TilerMark(size: 88)
            Text("Welcome to Tiler").font(.largeTitle.weight(.bold))
            Text("Arrange your Mac exactly the way you want.")
                .font(.title3).foregroundStyle(.secondary)
        }
    }

    private var why: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tiler needs one permission").font(.title.weight(.semibold))
            Text("Tiler needs Accessibility permission to detect and reposition application windows.")
                .font(.title3)
                .fixedSize(horizontal: false, vertical: true)
            Label("Tiler never reads document or window contents — only where windows are and how big they are.", systemImage: "lock.shield")
            Label("Tiler needs no network access. Nothing about your windows leaves your Mac.", systemImage: "hand.raised")
            Label("Tiler asks for nothing else.", systemImage: "checkmark.circle")
        }
        .frame(maxWidth: 460)
    }

    private var grant: some View {
        VStack(spacing: 18) {
            Image(systemName: "accessibility").font(.system(size: 52)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Text("Turn on Tiler in Accessibility").font(.title.weight(.semibold))
            Text("In System Settings › Privacy & Security › Accessibility, switch on Tiler. You can come straight back here — Tiler notices by itself.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 440)
            Button("Open Accessibility Settings") {
                env.accessibility.requestPermission()
                env.accessibility.openSystemSettings()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            if env.accessibility.isGranted {
                Label("Access granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Waiting for permission…").foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                if env.accessibility.suggestsReAdding {
                    Text(AccessibilityManager.reAddHint)
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                }
            }
        }
    }

    private var test: some View {
        VStack(spacing: 16) {
            LayoutGlyph(command: .snap(.leftHalf), emphasized: true, size: CGSize(width: 96, height: 64))
            Text("Test window movement").font(.title.weight(.semibold))
            Text("Tiler will move the front window of \(env.runtime.lastExternalApp?.localizedName ?? "another app") to the left half, then put it back.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)
            Button(isTesting ? "Moving…" : "Move a Window") {
                isTesting = true
                Task {
                    let moved = await env.executor.testWindowMovement()
                    testMessage = moved ? "It works. Tiler moved the window and put it back." : "Open any app window, then try again."
                    isTesting = false
                }
            }
            .disabled(isTesting || !env.accessibility.isGranted)
            if let testMessage {
                Text(testMessage).font(.callout)
            }
        }
    }

    private var ready: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(.green).accessibilityHidden(true)
            Text("You're ready.").font(.largeTitle.weight(.bold))
            Text("Tiler lives in the menu bar and stays out of your way until you need it.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Toggle("Launch Tiler at login", isOn: Binding(get: { env.loginItem.isEnabled }, set: { env.loginItem.setEnabled($0) }))
                .toggleStyle(.switch)
                .fixedSize()
        }
    }

    private var tutorial: some View {
        VStack(spacing: 20) {
            Text("Three ways to arrange").font(.title.weight(.semibold))
            HStack(alignment: .top, spacing: 14) {
                card(symbol: "cursorarrow.motionlines", title: "Drag", text: "Drag a window toward an edge.")
                card(symbol: "keyboard", title: "Shortcut", text: "Use shortcuts for instant placement.", combo: env.settings.activeProfile.combo(for: .snap(.leftHalf)))
                card(symbol: "rectangle.split.3x1", title: "Layout", text: "Build complete layouts for your workflow.")
            }
        }
    }

    private func card(symbol: String, title: String, text: String, combo: KeyCombo? = nil) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 30)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let combo { KeyCapsView(combo: combo) }
        }
        .frame(maxWidth: .infinity, minHeight: 170)
        .padding(14)
        .background(.quinary, in: RoundedRectangle(cornerRadius: TilerMetrics.radiusL, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button("Back") { go(Step(rawValue: step.rawValue - 1) ?? .welcome) }
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Circle().fill(item == step ? Color.accentColor : Color.secondary.opacity(0.35)).frame(width: 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
            Spacer()
            if step.rawValue <= Step.test.rawValue {
                Button("Set Up Later") { env.completeOnboarding() }
            }
            primaryButton
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch step {
        case .tutorial:
            Button("Start Using Tiler") { env.completeOnboarding() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        case .grant:
            Button("Continue") { go(.test) }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!env.accessibility.isGranted)
        default:
            Button("Continue") { go(Step(rawValue: step.rawValue + 1) ?? .tutorial) }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func go(_ next: Step) {
        withAnimation(TilerMetrics.animation(reduceMotion: reduceMotion)) { step = next }
    }
}
