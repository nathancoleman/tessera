/// Keep lookups lazy. Cross-process accessibility queries can be expensive.
package enum WindowLookup {
    package static func resolve<Window>(
        focused: () -> Window?, main: () -> Window?, containingFocus: () -> Window?,
        windows: () -> [Window], usable: (Window) -> Bool, visible: (Window) -> Bool
    ) -> Window? {
        if let window = focused(), usable(window) { return window }
        if let window = main(), usable(window) { return window }
        if let window = containingFocus(), usable(window) { return window }
        return windows().first { usable($0) && visible($0) }
    }
}
