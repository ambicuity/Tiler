import SwiftUI
import TilerKit

/// The real display arrangement (TilerDisplayPreview), drawn from canonical frames — so
/// displays left of or above the main one (negative coordinates) appear where they are.
struct DisplayArrangementView: View {
    let displays: [DisplayDescriptor]
    var excludedUUIDs: [String] = []
    var highlightedID: UInt32?
    var onSelect: ((DisplayDescriptor) -> Void)?

    var body: some View {
        GeometryReader { proxy in
            let bounds = displays.map(\.frame).reduce(CGRect.null) { $0.union($1) }
            let scale = bounds.isNull ? 1 : min((proxy.size.width - 16) / bounds.width, (proxy.size.height - 16) / bounds.height)
            let offset = CGPoint(
                x: (proxy.size.width - bounds.width * scale) / 2,
                y: (proxy.size.height - bounds.height * scale) / 2
            )
            ZStack(alignment: .topLeading) {
                ForEach(displays) { display in
                    let rect = CGRect(
                        x: offset.x + (display.frame.minX - bounds.minX) * scale,
                        y: offset.y + (display.frame.minY - bounds.minY) * scale,
                        width: display.frame.width * scale,
                        height: display.frame.height * scale
                    )
                    tile(display, highlighted: display.id == highlightedID, excluded: excludedUUIDs.contains(display.uuid))
                        .frame(width: max(rect.width - 4, 10), height: max(rect.height - 4, 10))
                        .offset(x: rect.minX + 2, y: rect.minY + 2)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Display arrangement")
    }

    private func tile(_ display: DisplayDescriptor, highlighted: Bool, excluded: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Button {
            onSelect?(display)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                if display.isMain {
                    Capsule().fill(.secondary.opacity(0.5)).frame(height: 3).padding(.bottom, 2)
                }
                Text(display.name).font(.callout.weight(.semibold)).lineLimit(1)
                Text(display.sizeDescription).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if excluded {
                    Label("Tiler off", systemImage: "pause.circle").font(.caption).foregroundStyle(.orange)
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(highlighted ? AnyShapeStyle(Color.accentColor.opacity(0.22)) : AnyShapeStyle(.quaternary), in: shape)
            .overlay(shape.strokeBorder(highlighted ? Color.accentColor : Color.secondary.opacity(0.5), lineWidth: highlighted ? 2 : 1))
            .opacity(excluded ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(onSelect == nil)
        .accessibilityLabel(accessibilityDescription(display, excluded: excluded))
    }

    private func accessibilityDescription(_ display: DisplayDescriptor, excluded: Bool) -> String {
        var parts = [display.name, "\(Int(display.frame.width)) by \(Int(display.frame.height)) points"]
        if display.isMain { parts.append("main display") }
        if display.isPortrait { parts.append("portrait") }
        if excluded { parts.append("Tiler is off on this display") }
        return parts.joined(separator: ", ")
    }
}
