import SwiftUI
import TilerKit

struct CommandPaletteView: View {
    @Bindable var model: CommandPaletteModel
    let run: (PaletteItem) -> Void
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        let results = model.results
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Search actions, layouts, profiles", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isSearchFocused)
                    .accessibilityLabel("Search Tiler commands")
                if let target = model.targetName {
                    Text(target).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                            row(item, isSelected: index == model.selected)
                                .id(item.id)
                                .onTapGesture { run(item) }
                        }
                        if results.isEmpty {
                            Text("No matches").foregroundStyle(.secondary).padding(24)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: model.selected) { _, index in
                    if results.indices.contains(index) { proxy.scrollTo(results[index].id) }
                }
            }
            Divider()
            HStack(spacing: 16) {
                Text("↑↓ browse")
                Text("⏎ apply")
                Text("esc close")
                Spacer()
                Text("\(results.count) result\(results.count == 1 ? "" : "s")")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
        }
        .frame(width: CommandPaletteController.size.width, height: CommandPaletteController.size.height)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { isSearchFocused = true }
    }

    private func row(_ item: PaletteItem, isSelected: Bool) -> some View {
        HStack(spacing: 12) {
            if let glyph = item.glyph {
                LayoutGlyph(regions: glyph, emphasized: isSelected)
            } else {
                Image(systemName: item.symbol).frame(width: TilerMetrics.glyphSize.width)
            }
            Text(item.title).lineLimit(1)
            Spacer()
            Text(item.kind.rawValue)
                .font(.caption)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
            if let combo = item.combo {
                KeyCapsView(combo: combo, compact: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.22)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
