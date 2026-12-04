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
    /// Pressing a shortcut again, when the window is already in place, moves it to the next display.
    public var cyclesDisplays: Bool
    public var shortcuts: [Shortcut]

    public init(
        overlayGrid: GridSize = GridSize(columns: 6, rows: 6),
        gap: Double = 0,
        overlayHotKey: HotKey? = AppSettings.defaultOverlayHotKey,
        showsPreview: Bool = true,
        cyclesDisplays: Bool = true,
        shortcuts: [Shortcut] = AppSettings.defaultShortcuts
    ) {
        self.overlayGrid = overlayGrid
        self.gap = gap
        self.overlayHotKey = overlayHotKey
        self.showsPreview = showsPreview
        self.cyclesDisplays = cyclesDisplays
        self.shortcuts = shortcuts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        overlayGrid = try c.decodeIfPresent(GridSize.self, forKey: .overlayGrid) ?? defaults.overlayGrid
        gap = try c.decodeIfPresent(Double.self, forKey: .gap) ?? defaults.gap
        overlayHotKey = try c.decodeIfPresent(HotKey.self, forKey: .overlayHotKey)
        showsPreview = try c.decodeIfPresent(Bool.self, forKey: .showsPreview) ?? defaults.showsPreview
        cyclesDisplays = try c.decodeIfPresent(Bool.self, forKey: .cyclesDisplays) ?? defaults.cyclesDisplays
        shortcuts = try c.decodeIfPresent([Shortcut].self, forKey: .shortcuts) ?? defaults.shortcuts
    }

    // Virtual key codes (kVK_* from HIToolbox/Events.h).
    private enum Key {
        static let one: UInt32 = 0x12
        static let left: UInt32 = 0x7B
        static let right: UInt32 = 0x7C
        static let down: UInt32 = 0x7D
        static let up: UInt32 = 0x7E
    }

    /// ⌘↓ opens the grid.
    public static let defaultOverlayHotKey = HotKey(keyCode: Key.down, modifiers: HotKey.command)

    /// Full screen, left and right halves, and center, on a 6×6 grid.
    public static var defaultShortcuts: [Shortcut] {
        let grid = GridSize(columns: 6, rows: 6)
        func cmd(_ key: UInt32) -> HotKey { HotKey(keyCode: key, modifiers: HotKey.command) }
        return [
            Shortcut(name: "Full Screen", grid: grid,
                     selection: GridSelection(minColumn: 0, minRow: 0, maxColumn: 5, maxRow: 5), hotKey: cmd(Key.up)),
            Shortcut(name: "Left", grid: grid,
                     selection: GridSelection(minColumn: 0, minRow: 0, maxColumn: 2, maxRow: 5), hotKey: cmd(Key.left)),
            Shortcut(name: "Right", grid: grid,
                     selection: GridSelection(minColumn: 3, minRow: 0, maxColumn: 5, maxRow: 5), hotKey: cmd(Key.right)),
            Shortcut(name: "Center", grid: grid,
                     selection: GridSelection(minColumn: 1, minRow: 1, maxColumn: 4, maxRow: 4), hotKey: cmd(Key.one)),
        ]
    }

    /// Settings built from an import, keeping defaults for anything it doesn't cover.
    public init(importing divvy: DivvyImport.Result) {
        self.init(
            overlayHotKey: divvy.overlayHotKey ?? AppSettings.defaultOverlayHotKey,
            cyclesDisplays: divvy.cyclesDisplays ?? true,
            shortcuts: divvy.shortcuts.isEmpty ? AppSettings.defaultShortcuts : divvy.shortcuts
        )
    }
}
