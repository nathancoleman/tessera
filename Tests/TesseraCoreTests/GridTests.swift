import CoreGraphics
import XCTest
@testable import TesseraCore

final class GridTests: XCTestCase {
    let screen = CGRect(x: 0, y: 25, width: 1200, height: 800)

    func testSelectionNormalizesDragDirection() {
        let s = GridSelection(from: GridCell(column: 4, row: 3), to: GridCell(column: 1, row: 0))
        XCTAssertEqual(s, GridSelection(minColumn: 1, minRow: 0, maxColumn: 4, maxRow: 3))
        XCTAssertEqual(s.columnSpan, 4)
        XCTAssertEqual(s.rowSpan, 4)
    }

    func testLeftHalf() {
        let grid = GridSize(columns: 2, rows: 1)
        let f = GridGeometry.frame(for: GridSelection(minColumn: 0, minRow: 0, maxColumn: 0, maxRow: 0), in: grid, bounds: screen)
        XCTAssertEqual(f, CGRect(x: 0, y: 25, width: 600, height: 800))
    }

    func testFullGridWithGapInsetsAllEdges() {
        let grid = GridSize(columns: 6, rows: 4)
        let f = GridGeometry.frame(for: .all(grid), in: grid, bounds: screen, gap: 10)
        XCTAssertEqual(f, CGRect(x: 10, y: 35, width: 1180, height: 780))
    }

    func testNeighboursAreExactlyOneGapApart() {
        let grid = GridSize(columns: 2, rows: 1)
        let left = GridGeometry.frame(for: GridSelection(minColumn: 0, minRow: 0, maxColumn: 0, maxRow: 0), in: grid, bounds: screen, gap: 12)
        let right = GridGeometry.frame(for: GridSelection(minColumn: 1, minRow: 0, maxColumn: 1, maxRow: 0), in: grid, bounds: screen, gap: 12)
        XCTAssertEqual(right.minX - left.maxX, 12)
        XCTAssertEqual(left.minX, 12)
        XCTAssertEqual(screen.maxX - right.maxX, 12)
    }

    func testCellAtPointClamps() {
        let grid = GridSize(columns: 4, rows: 2)
        let size = CGSize(width: 400, height: 200)
        XCTAssertEqual(GridGeometry.cell(at: CGPoint(x: 150, y: 150), in: grid, size: size), GridCell(column: 1, row: 1))
        XCTAssertEqual(GridGeometry.cell(at: CGPoint(x: -20, y: 500), in: grid, size: size), GridCell(column: 0, row: 1))
        XCTAssertEqual(GridGeometry.cell(at: CGPoint(x: 400, y: 0), in: grid, size: size), GridCell(column: 3, row: 0))
    }

    func testClampAndRescale() {
        let s = GridSelection(minColumn: 2, minRow: 0, maxColumn: 9, maxRow: 9)
        XCTAssertEqual(s.clamped(to: GridSize(columns: 4, rows: 3)), GridSelection(minColumn: 2, minRow: 0, maxColumn: 3, maxRow: 2))

        let rightHalf = GridSelection(minColumn: 1, minRow: 0, maxColumn: 1, maxRow: 0)
        XCTAssertEqual(
            rightHalf.rescaled(from: GridSize(columns: 2, rows: 1), to: GridSize(columns: 6, rows: 4)),
            GridSelection(minColumn: 3, minRow: 0, maxColumn: 5, maxRow: 3)
        )
    }

    func testSettingsRoundTripAndTolerateMissingKeys() throws {
        let settings = AppSettings()
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data), settings)

        let partial = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"gap": 8}"#.utf8))
        XCTAssertEqual(partial.gap, 8)
        XCTAssertEqual(partial.shortcuts.count, AppSettings.defaultShortcuts.count)
    }
}

final class DivvyImportTests: XCTestCase {
    /// Builds a keyed archive shaped like Divvy's, with its "Shortcut" class name.
    private func archive(_ items: [[String: Any]]) throws -> Data {
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.setClassName("Shortcut", for: FakeShortcut.self)
        archiver.encode(items.map(FakeShortcut.init), forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()
        return archiver.encodedData
    }

    func testParsesShortcutsAndGlobalHotKey() throws {
        let data = try archive([
            ["nameKey": "Left", "sizeColumns": 6, "sizeRows": 6, "selectionStartColumn": 0, "selectionEndColumn": 2,
             "selectionStartRow": 0, "selectionEndRow": 5, "keyComboCode": 123, "keyComboFlags": 9437184, "enabled": true],
            ["nameKey": "Center", "sizeColumns": 6, "sizeRows": 6, "selectionStartColumn": 1, "selectionEndColumn": 4,
             "selectionStartRow": 1, "selectionEndRow": 4, "keyComboCode": 18, "keyComboFlags": 1048576, "enabled": true],
            ["nameKey": "Off", "sizeColumns": 2, "sizeRows": 2, "selectionStartColumn": 0, "selectionEndColumn": 0,
             "selectionStartRow": 0, "selectionEndRow": 0, "keyComboCode": 0, "keyComboFlags": 0, "enabled": false],
        ])
        let result = try XCTUnwrap(DivvyImport.parse(
            shortcutsData: data,
            globalHotkey: ["keyCode": 125, "modifiers": 8388864],
            useGlobalHotkey: true,
            monitorCycling: true
        ))

        XCTAssertEqual(result.overlayHotKey, HotKey(keyCode: 125, modifiers: HotKey.command))
        XCTAssertEqual(result.cyclesDisplays, true)
        XCTAssertEqual(result.shortcuts.map(\.name), ["Left", "Center"])
        XCTAssertEqual(result.shortcuts[0].hotKey, HotKey(keyCode: 123, modifiers: HotKey.command))
        XCTAssertEqual(result.shortcuts[0].selection, GridSelection(minColumn: 0, minRow: 0, maxColumn: 2, maxRow: 5))
        XCTAssertEqual(result.shortcuts[1].grid, GridSize(columns: 6, rows: 6))
    }

    func testDefaultsMatchDivvyStyleSet() {
        let names = AppSettings.defaultShortcuts.map(\.name)
        XCTAssertEqual(names, ["Full Screen", "Left", "Right", "Center"])
        XCTAssertEqual(AppSettings.defaultOverlayHotKey, HotKey(keyCode: 125, modifiers: HotKey.command))
    }
}

@objc(FakeShortcut)
private final class FakeShortcut: NSObject, NSCoding {
    let values: [String: Any]
    init(_ values: [String: Any]) { self.values = values }
    required init?(coder: NSCoder) { values = [:] }

    func encode(with coder: NSCoder) {
        for (key, value) in values {
            switch value {
            case let s as String: coder.encode(s, forKey: key)
            case let b as Bool: coder.encode(b, forKey: key)
            case let i as Int: coder.encode(Int64(i), forKey: key)
            default: break
            }
        }
    }
}
