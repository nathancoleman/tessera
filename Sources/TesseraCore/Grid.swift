import CoreGraphics

/// The number of columns and rows a screen is divided into.
public struct GridSize: Codable, Hashable, Sendable {
    public var columns: Int
    public var rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = max(1, columns)
        self.rows = max(1, rows)
    }

    public static let range = 1...16
}

/// One cell of a grid, zero-based from the top-left.
public struct GridCell: Hashable, Sendable {
    public var column: Int
    public var row: Int

    public init(column: Int, row: Int) {
        self.column = column
        self.row = row
    }
}

/// An inclusive, normalized rectangle of grid cells.
public struct GridSelection: Codable, Hashable, Sendable {
    public var minColumn: Int
    public var minRow: Int
    public var maxColumn: Int
    public var maxRow: Int

    public init(minColumn: Int, minRow: Int, maxColumn: Int, maxRow: Int) {
        self.minColumn = min(minColumn, maxColumn)
        self.maxColumn = max(minColumn, maxColumn)
        self.minRow = min(minRow, maxRow)
        self.maxRow = max(minRow, maxRow)
    }

    /// The selection spanned by dragging from one cell to another, in either direction.
    public init(from start: GridCell, to end: GridCell) {
        self.init(minColumn: start.column, minRow: start.row, maxColumn: end.column, maxRow: end.row)
    }

    /// The whole grid.
    public static func all(_ grid: GridSize) -> GridSelection {
        GridSelection(minColumn: 0, minRow: 0, maxColumn: grid.columns - 1, maxRow: grid.rows - 1)
    }

    public var columnSpan: Int { maxColumn - minColumn + 1 }
    public var rowSpan: Int { maxRow - minRow + 1 }

    public func contains(_ cell: GridCell) -> Bool {
        (minColumn...maxColumn).contains(cell.column) && (minRow...maxRow).contains(cell.row)
    }

    /// The selection limited to the cells that exist in `grid`.
    public func clamped(to grid: GridSize) -> GridSelection {
        func clamp(_ value: Int, _ upper: Int) -> Int { min(max(value, 0), upper - 1) }
        return GridSelection(
            minColumn: clamp(minColumn, grid.columns),
            minRow: clamp(minRow, grid.rows),
            maxColumn: clamp(maxColumn, grid.columns),
            maxRow: clamp(maxRow, grid.rows)
        )
    }

    /// The same region of the screen expressed in another grid, rounded to the nearest cells.
    public func rescaled(from old: GridSize, to new: GridSize) -> GridSelection {
        func scale(_ value: Int, _ from: Int, _ to: Int) -> Int {
            Int((Double(value) * Double(to) / Double(from)).rounded())
        }
        let minC = scale(minColumn, old.columns, new.columns)
        let maxC = max(minC, scale(maxColumn + 1, old.columns, new.columns) - 1)
        let minR = scale(minRow, old.rows, new.rows)
        let maxR = max(minR, scale(maxRow + 1, old.rows, new.rows) - 1)
        return GridSelection(minColumn: minC, minRow: minR, maxColumn: maxC, maxRow: maxR).clamped(to: new)
    }
}

public enum GridGeometry {
    /// The frame a window takes for `selection`, inside `bounds` (top-left origin, y grows down).
    ///
    /// `gap` is the space between windows and around the screen edge: edges get the full gap,
    /// neighbouring cells get half each so two windows end up exactly `gap` apart.
    public static func frame(
        for selection: GridSelection,
        in grid: GridSize,
        bounds: CGRect,
        gap: CGFloat = 0
    ) -> CGRect {
        let selection = selection.clamped(to: grid)
        let cellWidth = bounds.width / CGFloat(grid.columns)
        let cellHeight = bounds.height / CGFloat(grid.rows)

        var left = bounds.minX + CGFloat(selection.minColumn) * cellWidth
        var right = bounds.minX + CGFloat(selection.maxColumn + 1) * cellWidth
        var top = bounds.minY + CGFloat(selection.minRow) * cellHeight
        var bottom = bounds.minY + CGFloat(selection.maxRow + 1) * cellHeight

        if gap > 0 {
            left += selection.minColumn == 0 ? gap : gap / 2
            right -= selection.maxColumn == grid.columns - 1 ? gap : gap / 2
            top += selection.minRow == 0 ? gap : gap / 2
            bottom -= selection.maxRow == grid.rows - 1 ? gap : gap / 2
        }

        return CGRect(
            x: left.rounded(),
            y: top.rounded(),
            width: max(1, (right - left).rounded()),
            height: max(1, (bottom - top).rounded())
        )
    }

    /// The cell under `point` in a grid drawn across `size`, clamped to the grid.
    public static func cell(at point: CGPoint, in grid: GridSize, size: CGSize) -> GridCell {
        guard size.width > 0, size.height > 0 else { return GridCell(column: 0, row: 0) }
        let column = Int((point.x / size.width * CGFloat(grid.columns)).rounded(.down))
        let row = Int((point.y / size.height * CGFloat(grid.rows)).rounded(.down))
        return GridCell(
            column: min(max(column, 0), grid.columns - 1),
            row: min(max(row, 0), grid.rows - 1)
        )
    }
}
