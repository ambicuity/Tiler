import SwiftUI
import TilerKit

struct SnapModeView: View {
    @Bindable var model: SnapModeModel
    let commit: (Int) -> Void
    let cancel: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(contrast == .increased ? 0.5 : 0.28)
                .onTapGesture(perform: cancel)
                .accessibilityHidden(true)
            if let display = model.display {
                ForEach(Array(model.regions.enumerated()), id: \.element.id) { index, region in
                    if let frame = model.frame(for: index) {
                        zone(index: index, region: region)
                            .frame(width: frame.width - 8, height: frame.height - 8)
                            .offset(x: frame.minX - display.frame.minX + 4, y: frame.minY - display.frame.minY + 4)
                    }
                }
            }
            hud
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 48)
        }
        .animation(TilerMetrics.animation(reduceMotion: reduceMotion), value: model.selected)
        .animation(TilerMetrics.animation(reduceMotion: reduceMotion), value: model.setIndex)
    }

    private func zone(index: Int, region: LayoutRegion) -> some View {
        let isSelected = index == model.selected
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            commit(index)
        } label: {
            HStack(spacing: 10) {
                if index < 9 {
                    Text("\(index + 1)")
                        .font(.title3.weight(.semibold))
                        .frame(minWidth: 30, minHeight: 30)
                        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                Text(region.displayName).font(isSelected ? .title3.weight(.semibold) : .body)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isSelected {
                    shape.fill(.clear).glassEffect(.regular.tint(Color.accentColor.opacity(0.4)), in: shape)
                } else {
                    shape.fill(.white.opacity(0.07))
                }
            }
            .overlay(shape.strokeBorder(.white.opacity(isSelected ? 0.8 : 0.3), lineWidth: isSelected ? 2 : 1.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Zone \(index + 1), \(region.displayName)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var hud: some View {
        HStack(spacing: 14) {
            Text("Snapping **\(model.appName)**")
            Divider().frame(height: 18)
            Text(model.currentSet?.name ?? "").foregroundStyle(.secondary)
            Divider().frame(height: 18)
            Text("1–9 pick zone · arrows move · ⏎ place · ⇥ next set · esc exit")
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
