import SwiftUI

/// A grid of cells the user drags across to pick a selection.
struct GridSelectorView: View {
    let grid: GridSize
    @Binding var selection: GridSelection?
    var isEnabled = true
    var cornerRadius: CGFloat = 6
    var spacing: CGFloat = 4
    /// Called when a drag ends, with the final selection.
    var onCommit: ((GridSelection) -> Void)?

    @State private var dragStart: GridCell?
    @State private var hovered: GridCell?

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let cellWidth = (size.width - spacing * CGFloat(grid.columns - 1)) / CGFloat(grid.columns)
            let cellHeight = (size.height - spacing * CGFloat(grid.rows - 1)) / CGFloat(grid.rows)

            ZStack(alignment: .topLeading) {
                ForEach(0..<grid.rows, id: \.self) { row in
                    ForEach(0..<grid.columns, id: \.self) { column in
                        let cell = GridCell(column: column, row: row)
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(fill(for: cell))
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                            )
                            .frame(width: max(0, cellWidth), height: max(0, cellHeight))
                            .offset(
                                x: CGFloat(column) * (cellWidth + spacing),
                                y: CGFloat(row) * (cellHeight + spacing)
                            )
                    }
                }

                if let selection {
                    let s = selection.clamped(to: grid)
                    RoundedRectangle(cornerRadius: cornerRadius + 2, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .frame(
                            width: CGFloat(s.columnSpan) * cellWidth + CGFloat(s.columnSpan - 1) * spacing,
                            height: CGFloat(s.rowSpan) * cellHeight + CGFloat(s.rowSpan - 1) * spacing
                        )
                        .offset(
                            x: CGFloat(s.minColumn) * (cellWidth + spacing),
                            y: CGFloat(s.minRow) * (cellHeight + spacing)
                        )
                        .animation(.spring(response: 0.18, dampingFraction: 0.9), value: s)
                        .allowsHitTesting(false)
                }
            }
            // The cells are positioned with offsets, which don't size the stack; without this
            // frame only the first cell would take hover and drags.
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard isEnabled else { return }
                switch phase {
                case .active(let point):
                    hovered = GridGeometry.cell(at: point, in: grid, size: size)
                case .ended:
                    hovered = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard isEnabled else { return }
                        let start = dragStart ?? GridGeometry.cell(at: value.startLocation, in: grid, size: size)
                        dragStart = start
                        let current = GridGeometry.cell(at: value.location, in: grid, size: size)
                        selection = GridSelection(from: start, to: current)
                    }
                    .onEnded { _ in
                        guard isEnabled else { return }
                        dragStart = nil
                        if let selection { onCommit?(selection) }
                    }
            )
        }
        .opacity(isEnabled ? 1 : 0.45)
    }

    private func fill(for cell: GridCell) -> Color {
        if let selection, selection.clamped(to: grid).contains(cell) {
            return Color.accentColor.opacity(0.55)
        }
        if cell == hovered {
            return Color.accentColor.opacity(0.2)
        }
        return Color.primary.opacity(0.07)
    }
}

/// A small, read-only picture of a shortcut's placement.
struct GridGlyph: View {
    let grid: GridSize
    let selection: GridSelection

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let s = selection.clamped(to: grid)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.35), lineWidth: 1)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.accentColor)
                    .frame(
                        width: max(2, w * CGFloat(s.columnSpan) / CGFloat(grid.columns) - 3),
                        height: max(2, h * CGFloat(s.rowSpan) / CGFloat(grid.rows) - 3)
                    )
                    .offset(
                        x: w * CGFloat(s.minColumn) / CGFloat(grid.columns) + 1.5,
                        y: h * CGFloat(s.minRow) / CGFloat(grid.rows) + 1.5
                    )
            }
        }
    }
}
