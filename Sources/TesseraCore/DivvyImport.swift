import Foundation

/// Reads shortcuts and the grid hot key from Divvy's preferences (`com.mizage.Divvy`).
public enum DivvyImport {
    public static let domain = "com.mizage.Divvy"

    public struct Result: Equatable {
        public var overlayHotKey: HotKey?
        public var shortcuts: [Shortcut]
        public var cyclesDisplays: Bool?
    }

    /// Imports from the Divvy preferences of the current user, if Divvy has saved any.
    public static func fromPreferences() -> Result? {
        let shortcutsData = CFPreferencesCopyAppValue("shortcuts" as CFString, domain as CFString) as? Data
        let global = CFPreferencesCopyAppValue("globalHotkey" as CFString, domain as CFString) as? [String: Any]
        let useGlobal = CFPreferencesCopyAppValue("useGlobalHotkey" as CFString, domain as CFString) as? Bool
        let cycling = CFPreferencesCopyAppValue("useMonitorCycling" as CFString, domain as CFString) as? Bool
        guard let shortcutsData else { return nil }
        return parse(shortcutsData: shortcutsData, globalHotkey: global, useGlobalHotkey: useGlobal, monitorCycling: cycling)
    }

    public static func parse(
        shortcutsData: Data,
        globalHotkey: [String: Any]?,
        useGlobalHotkey: Bool?,
        monitorCycling: Bool?
    ) -> Result? {
        guard let shortcuts = shortcuts(fromArchive: shortcutsData) else { return nil }

        var overlay: HotKey?
        if useGlobalHotkey != false,
           let code = (globalHotkey?["keyCode"] as? NSNumber)?.uint32Value,
           let mods = (globalHotkey?["modifiers"] as? NSNumber)?.uint32Value {
            // Stored as Carbon modifiers, with the "function key" bit set for arrows; keep only
            // the four modifier bits.
            overlay = HotKey(keyCode: code, modifiers: mods & (HotKey.command | HotKey.shift | HotKey.option | HotKey.control))
        }
        return Result(overlayHotKey: overlay, shortcuts: shortcuts, cyclesDisplays: monitorCycling)
    }

    /// Decodes Divvy's keyed archive of `Shortcut` objects, mapping its class to a stand-in.
    static func shortcuts(fromArchive data: Data) -> [Shortcut]? {
        guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        unarchiver.requiresSecureCoding = false
        unarchiver.setClass(ArchivedShortcut.self, forClassName: "Shortcut")
        defer { unarchiver.finishDecoding() }
        guard let items = unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? [ArchivedShortcut] else {
            return nil
        }
        return items.filter(\.enabled).map { item in
            let grid = GridSize(columns: item.columns, rows: item.rows)
            return Shortcut(
                name: item.name,
                grid: grid,
                selection: item.selection,
                hotKey: item.keyCode >= 0 ? HotKey(keyCode: UInt32(item.keyCode), cocoaFlags: item.flags) : nil
            )
        }
    }
}

/// Divvy's archived `Shortcut`, decoded field by field.
@objc(TesseraArchivedDivvyShortcut)
final class ArchivedShortcut: NSObject, NSCoding {
    let name: String
    let columns: Int
    let rows: Int
    let selection: GridSelection
    let keyCode: Int
    let flags: UInt64
    let enabled: Bool

    init?(coder: NSCoder) {
        name = coder.decodeObject(forKey: "nameKey") as? String ?? "Shortcut"
        columns = coder.decodeInteger(forKey: "sizeColumns")
        rows = coder.decodeInteger(forKey: "sizeRows")
        selection = GridSelection(
            minColumn: coder.decodeInteger(forKey: "selectionStartColumn"),
            minRow: coder.decodeInteger(forKey: "selectionStartRow"),
            maxColumn: coder.decodeInteger(forKey: "selectionEndColumn"),
            maxRow: coder.decodeInteger(forKey: "selectionEndRow")
        )
        keyCode = coder.containsValue(forKey: "keyComboCode") ? coder.decodeInteger(forKey: "keyComboCode") : -1
        flags = UInt64(bitPattern: coder.decodeInt64(forKey: "keyComboFlags"))
        enabled = coder.containsValue(forKey: "enabled") ? coder.decodeBool(forKey: "enabled") : true
        guard columns > 0, rows > 0 else { return nil }
    }

    func encode(with coder: NSCoder) {}
}

extension HotKey {
    /// Converts NSEvent modifier flags (as Divvy stores them) to Carbon modifiers.
    public init(keyCode: UInt32, cocoaFlags flags: UInt64) {
        var mods: UInt32 = 0
        if flags & (1 << 20) != 0 { mods |= HotKey.command }
        if flags & (1 << 17) != 0 { mods |= HotKey.shift }
        if flags & (1 << 19) != 0 { mods |= HotKey.option }
        if flags & (1 << 18) != 0 { mods |= HotKey.control }
        self.init(keyCode: keyCode, modifiers: mods)
    }
}
