import SwiftUI
import TilerKit

/// Interactive, display-proportioned region editor.
///
/// While a region is being moved or resized the canvas edits a local draft, drawn
/// immediately, and commits it once when the drag ends — so dragging stays smooth
/// instead of saving the whole configuration on every mouse movement. Each commit is
/// reported with an action name so the editor can register it for Undo.
///
/// Keyboard (canvas focused, a region selected): arrows move 1 %, ⇧-arrows 10 %,
/// ⌥-arrows resize by moving the right or bottom edge (the neighbour follows),
/// Tab / ⇧Tab select the next / previous region, ⌫ deletes, Esc deselects.
struct LayoutCanvas: View {
    static let grid = 0.01
    static let largeStep = 0.1
    /// Drags are measured in the canvas's space. A region's own local space moves while it
    /// is being dragged or resized, which made translations shrink and the region lag
    /// behind the cursor.
    static let space = "LayoutCanvas"

    let regions: [LayoutRegion]
    let aspectRatio: CGFloat
    @Binding var selection: UUID?
    /// New regions plus the undo action name ("Move Region", "Resize Region"…).
    let onChange: ([LayoutRegion], String) -> Void
    /// Reads the saved regions at the moment a key is pressed. The key handler can run
    /// with a `regions` value from before an Edit-menu Undo, and editing that stale copy
    /// silently threw the undo away.
    let latestRegions: () -> [LayoutRegion]

    /// Regions as they were when the current drag began.
    @State private var dragBase: [LayoutRegion]?
    /// Regions being shown while a drag is in progress.
    @State private var draft: [LayoutRegion]?
    @State private var dragAction = "Move Region"
    @FocusState private var isFocused: Bool

    private var shown: [LayoutRegion] { draft ?? regions }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.quinary)
                    .strokeBorder(.separator, lineWidth: 1)
                    .onTapGesture {
                        selection = nil
                        isFocused = true
                    }
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, region in
                    regionView(region, index: index, in: size)
                }
            }
            .coordinateSpace(.named(Self.space))
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .focusable()
        .focused($isFocused)
        .onKeyPress(keys: Self.handledKeys) { press in
            handleKey(press)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layout regions")
        .accessibilityHint("Arrow keys move the selected region, Option-arrow keys resize it, Tab selects the next region.")
    }

    private func regionView(_ region: LayoutRegion, index: Int, in size: CGSize) -> some View {
        let rect = CGRect(
            x: region.unitRect.x * size.width, y: region.unitRect.y * size.height,
            width: region.unitRect.width * size.width, height: region.unitRect.height * size.height
        ).insetBy(dx: 2, dy: 2)
        let isSelected = region.id == selection
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let width = max(rect.width, 8), height = max(rect.height, 8)
        return shape
            .fill(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.26)) : AnyShapeStyle(.primary.opacity(0.07)))
            .overlay(shape.strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.6), lineWidth: isSelected ? 2 : 1))
            .overlay(alignment: .topLeading) { label(region, index: index) }
            .overlay(alignment: .leading) { handle(region, edge: .left, size: size, vertical: true) }
            .overlay(alignment: .trailing) { handle(region, edge: .right, size: size, vertical: true) }
            .overlay(alignment: .top) { handle(region, edge: .top, size: size, vertical: false) }
            .overlay(alignment: .bottom) { handle(region, edge: .bottom, size: size, vertical: false) }
            .frame(width: width, height: height)
            .contentShape(shape)
            .onTapGesture {
                selection = region.id
                isFocused = true
            }
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
                    .onChanged { value in
                        let base = beginDrag(action: "Move Region")
                        if selection != region.id { selection = region.id }
                        draft = LayoutEditing.move(
                            base, id: region.id,
                            by: (dx: value.translation.width / size.width, dy: value.translation.height / size.height),
                            grid: Self.grid
                        )
                    }
                    .onEnded { _ in endDrag() }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Region \(index + 1), \(region.displayName)")
            .accessibilityValue(region.unitRect.percentDescription)
            .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { selection = region.id }
            // Place the region last. `.position` moves the view's layout frame, so the tap
            // and drag gestures, the resize handles and the accessibility frame all sit
            // where the region is drawn. (`.offset` only moved the drawing: every region's
            // hit area stayed stacked at the canvas's top-left corner.)
            .position(x: rect.minX + width / 2, y: rect.minY + height / 2)
    }

    private func label(_ region: LayoutRegion, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text("\(index + 1)")
                    .font(.caption.weight(.bold))
                    .frame(minWidth: 18, minHeight: 18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                if let assignment = region.assignment {
                    AppIconView(bundleIdentifier: assignment.bundleIdentifier, size: 16)
                }
                Text(region.displayName).font(.callout.weight(.semibold)).lineLimit(1)
            }
            Text(region.unitRect.percentDescription).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(8)
        .allowsHitTesting(false)
    }

    /// Which resize cursor a handle shows.
    static func resizePosition(for edge: RegionEdge) -> FrameResizePosition {
        switch edge {
        case .left: .leading
        case .right: .trailing
        case .top: .top
        case .bottom: .bottom
        }
    }

    @ViewBuilder
    private func handle(_ region: LayoutRegion, edge: RegionEdge, size: CGSize, vertical: Bool) -> some View {
        if region.id == selection {
            Capsule()
                .fill(Color.accentColor)
                .frame(width: vertical ? 5 : 28, height: vertical ? 28 : 5)
                .padding(vertical ? .horizontal : .vertical, 1)
                .contentShape(Rectangle().inset(by: -6))
                // SwiftUI owns the cursor while the pointer is over the handle and resets it
                // when the handle goes away. (Manual NSCursor push/pop left the resize
                // cursor stuck if the region was deselected while hovered.)
                .pointerStyle(.frameResize(position: Self.resizePosition(for: edge)))
                .highPriorityGesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                        .onChanged { value in
                            let base = beginDrag(action: "Resize Region")
                            guard let original = base.first(where: { $0.id == region.id })?.unitRect else { return }
                            let target: Double = switch edge {
                            case .left: original.x + value.translation.width / size.width
                            case .right: original.maxX + value.translation.width / size.width
                            case .top: original.y + value.translation.height / size.height
                            case .bottom: original.maxY + value.translation.height / size.height
                            }
                            // Like a splitter: the region across the edge resizes too.
                            draft = LayoutEditing.moveSharedEdge(base, id: region.id, edge: edge, to: target, grid: Self.grid)
                        }
                        .onEnded { _ in endDrag() }
                )
                .accessibilityHidden(true)
        }
    }

    // MARK: - Keyboard

    /// What the Mac keys actually send: Delete (⌫) is U+007F, not SwiftUI's `.delete`
    /// (U+0008), and ⇧Tab arrives as back-tab (U+0019), not `.tab` with Shift.
    static let backspace = KeyEquivalent("\u{7F}")
    static let backTab = KeyEquivalent("\u{19}")
    static let handledKeys: Set<KeyEquivalent> = [
        .leftArrow, .rightArrow, .upArrow, .downArrow,
        .tab, backTab, .delete, backspace, .deleteForward, .escape,
    ]

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let regions = latestRegions()
        switch press.key {
        case .tab:
            return selectAdjacent(by: press.modifiers.contains(.shift) ? -1 : 1, in: regions)
        case Self.backTab:
            return selectAdjacent(by: -1, in: regions)
        case .escape:
            guard selection != nil else { return .ignored }
            selection = nil
            return .handled
        case .delete, Self.backspace, .deleteForward:
            guard let id = selection else { return .ignored }
            selection = nil
            onChange(LayoutEditing.delete(regions, id: id), "Delete Region")
            return .handled
        default:
            break
        }
        guard let id = selection, let direction = Self.direction(for: press.key) else { return .ignored }
        let step = press.modifiers.contains(.shift) ? Self.largeStep : Self.grid
        let resize = press.modifiers.contains(.option)
        onChange(
            LayoutEditing.nudge(regions, id: id, toward: direction, by: step, resize: resize),
            resize ? "Resize Region" : "Move Region"
        )
        return .handled
    }

    /// Tab / ⇧Tab walk the regions. Past the last (or before the first) region the key is
    /// not handled, so focus moves on and keyboard users are never trapped in the canvas.
    private func selectAdjacent(by offset: Int, in regions: [LayoutRegion]) -> KeyPress.Result {
        guard !regions.isEmpty else { return .ignored }
        let current = regions.firstIndex { $0.id == selection }
        let next = current.map { $0 + offset } ?? (offset > 0 ? 0 : regions.count - 1)
        guard regions.indices.contains(next) else {
            selection = nil
            return .ignored
        }
        selection = regions[next].id
        return .handled
    }

    private static func direction(for key: KeyEquivalent) -> Direction? {
        switch key {
        case .leftArrow: .left
        case .rightArrow: .right
        case .upArrow: .up
        case .downArrow: .down
        default: nil
        }
    }

    // MARK: - Drag lifecycle

    /// The regions the current drag is based on (captured on its first event).
    private func beginDrag(action: String) -> [LayoutRegion] {
        if let dragBase { return dragBase }
        dragBase = regions
        dragAction = action
        isFocused = true
        return regions
    }

    /// Commits the draft once, then goes back to showing the saved regions.
    private func endDrag() {
        if let draft, draft != regions { onChange(draft, dragAction) }
        draft = nil
        dragBase = nil
    }
}
