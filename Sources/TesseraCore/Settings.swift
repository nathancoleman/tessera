import Foundation

/// A global key combination, stored as a virtual key code plus Carbon modifier flags.
public struct HotKey: Codable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Carbon modifier bits (cmdKey, shiftKey, optionKey, controlKey from HIToolbox/Events.h).
    public static let command: UInt32 = 1 << 8
    public static let shift: UInt32 = 1 << 9
    public static let option: UInt32 = 1 << 11
    public static let control: UInt32 = 1 << 12

    /// Modifier symbols in the order macOS menus show them.
    public var modifierSymbols: String {
        var s = ""
        if modifiers & Self.control != 0 { s += "⌃" }
        if modifiers & Self.option != 0 { s += "⌥" }
        if modifiers & Self.shift != 0 { s += "⇧" }
        if modifiers & Self.command != 0 { s += "⌘" }
        return s
    }
}

/// A saved window placement: a selection on its own grid, with an optional global hot key.
public struct Shortcut: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var grid: GridSize
    public var selection: GridSelection
    public var hotKey: HotKey?

    public init(id: UUID = UUID(), name: String, grid: GridSize, selection: GridSelection, hotKey: HotKey? = nil) {
        self.id = id
        self.name = name
        self.grid = grid
        self.selection = selection.clamped(to: grid)
        self.hotKey = hotKey
    }
}

public struct AppSettings: Codable, Hashable, Sendable {
    /// The grid shown in the overlay.
    public var overlayGrid: GridSize
    /// Space between arranged windows and the screen edges, in points.
    public var gap: Double
    /// Opens the grid overlay.
    public var overlayHotKey: HotKey?
    /// Show the live placement preview on screen while dragging.
    public var showsPreview: Bool
    public var shortcuts: [Shortcut]

    public init(
        overlayGrid: GridSize = GridSize(columns: 6, rows: 4),
        gap: Double = 0,
        overlayHotKey: HotKey? = AppSettings.defaultOverlayHotKey,
        showsPreview: Bool = true,
        shortcuts: [Shortcut] = AppSettings.defaultShortcuts
    ) {
        self.overlayGrid = overlayGrid
        self.gap = gap
        self.overlayHotKey = overlayHotKey
        self.showsPreview = showsPreview
        self.shortcuts = shortcuts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        overlayGrid = try c.decodeIfPresent(GridSize.self, forKey: .overlayGrid) ?? defaults.overlayGrid
        gap = try c.decodeIfPresent(Double.self, forKey: .gap) ?? defaults.gap
        overlayHotKey = try c.decodeIfPresent(HotKey.self, forKey: .overlayHotKey)
        showsPreview = try c.decodeIfPresent(Bool.self, forKey: .showsPreview) ?? defaults.showsPreview
        shortcuts = try c.decodeIfPresent([Shortcut].self, forKey: .shortcuts) ?? defaults.shortcuts
    }

    // Virtual key codes (kVK_* from HIToolbox/Events.h).
    private enum Key {
        static let space: UInt32 = 0x31
        static let returnKey: UInt32 = 0x24
        static let left: UInt32 = 0x7B
        static let right: UInt32 = 0x7C
        static let down: UInt32 = 0x7D
        static let up: UInt32 = 0x7E
        static let c: UInt32 = 0x08
        static let d: UInt32 = 0x02
        static let f: UInt32 = 0x03
        static let g: UInt32 = 0x05
        static let e: UInt32 = 0x0E
        static let t: UInt32 = 0x11
    }

    private static let ctrlOpt = HotKey.control | HotKey.option

    public static let defaultOverlayHotKey = HotKey(keyCode: Key.space, modifiers: ctrlOpt)

    public static var defaultShortcuts: [Shortcut] {
        let halves = GridSize(columns: 2, rows: 2)
        let thirds = GridSize(columns: 3, rows: 1)
        let center = GridSize(columns: 6, rows: 6)
        func hk(_ key: UInt32) -> HotKey { HotKey(keyCode: key, modifiers: ctrlOpt) }
        return [
            Shortcut(name: "Maximize", grid: GridSize(columns: 1, rows: 1),
                     selection: GridSelection(minColumn: 0, minRow: 0, maxColumn: 0, maxRow: 0), hotKey: hk(Key.returnKey)),
            Shortcut(name: "Left Half", grid: halves,
                     selection: GridSelection(minColumn: 0, minRow: 0, maxColumn: 0, maxRow: 1), hotKey: hk(Key.left)),
            Shortcut(name: "Right Half", grid: halves,
                     selection: GridSelection(minColumn: 1, minRow: 0, maxColumn: 1, maxRow: 1), hotKey: hk(Key.right)),
            Shortcut(name: "Top Half", grid: halves,
                     selection: GridSelection(minColumn: 0, minRow: 0, maxColumn: 1, maxRow: 0), hotKey: hk(Key.up)),
            Shortcut(name: "Bottom Half", grid: halves,
                     selection: GridSelection(minColumn: 0, minRow: 1, maxColumn: 1, maxRow: 1), hotKey: hk(Key.down)),
            Shortcut(name: "Center", grid: center,
                     selection: GridSelection(minColumn: 1, minRow: 1, maxColumn: 4, maxRow: 4), hotKey: hk(Key.c)),
            Shortcut(name: "Left Third", grid: thirds,
                     selection: GridSelection(minColumn: 0, minRow: 0, maxColumn: 0, maxRow: 0), hotKey: hk(Key.d)),
            Shortcut(name: "Center Third", grid: thirds,
                     selection: GridSelection(minColumn: 1, minRow: 0, maxColumn: 1, maxRow: 0), hotKey: hk(Key.f)),
            Shortcut(name: "Right Third", grid: thirds,
                     selection: GridSelection(minColumn: 2, minRow: 0, maxColumn: 2, maxRow: 0), hotKey: hk(Key.g)),
            Shortcut(name: "Left Two Thirds", grid: thirds,
                     selection: GridSelection(minColumn: 0, minRow: 0, maxColumn: 1, maxRow: 0), hotKey: hk(Key.e)),
            Shortcut(name: "Right Two Thirds", grid: thirds,
                     selection: GridSelection(minColumn: 1, minRow: 0, maxColumn: 2, maxRow: 0), hotKey: hk(Key.t)),
        ]
    }
}
