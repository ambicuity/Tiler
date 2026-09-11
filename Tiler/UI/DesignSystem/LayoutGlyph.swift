import SwiftUI
import TilerKit

/// A miniature display with filled regions (TilerLayoutPreview). Drawn from the same
/// `UnitRect`s the engine applies, so previews can never disagree with placement.
struct LayoutGlyph: View {
    var regions: [UnitRect]
    var emphasized = false
    var size = TilerMetrics.glyphSize

    private let inset: CGFloat = 2

    var body: some View {
        let width = size.width - inset * 2
        let height = size.height - inset * 2
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: size.height * 0.2, style: .continuous)
                .fill(.quaternary)
                .strokeBorder(.secondary.opacity(0.7), lineWidth: 1)
            ForEach(regions.indices, id: \.self) { index in
                let rect = regions[index]
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(emphasized ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.72)))
                    .frame(width: max(1, rect.width * width - 1.5), height: max(1, rect.height * height - 1.5))
                    .offset(x: inset + rect.x * width + 0.75, y: inset + rect.y * height + 0.75)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

extension LayoutGlyph {
    init(command: TilerCommand, emphasized: Bool = false, size: CGSize = TilerMetrics.glyphSize) {
        self.init(regions: CommandCatalog.info(for: command).glyph.map { [$0] } ?? [], emphasized: emphasized, size: size)
    }

    init(layout: Layout, emphasized: Bool = false, size: CGSize = TilerMetrics.glyphSize) {
        self.init(regions: layout.regions.map(\.unitRect), emphasized: emphasized, size: size)
    }
}
