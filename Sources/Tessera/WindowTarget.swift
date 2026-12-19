import AppKit
import ApplicationServices
import TesseraCore

enum Accessibility {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt once; afterwards opens the Accessibility pane in System Settings.
    static func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            openSettings()
        }
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Another app's window, reached through the Accessibility API.
struct WindowTarget {
    let element: AXUIElement
    let app: NSRunningApplication

    /// The focused window of the frontmost app (never Tessera itself).
    static func focused() -> WindowTarget? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { return nil }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        func resolve() -> WindowTarget? {
            let window: AXUIElement? = WindowLookup.resolve(
                focused: { axApp.value(kAXFocusedWindowAttribute) },
                main: { axApp.value(kAXMainWindowAttribute) },
                containingFocus: {
                    let focus: AXUIElement? = axApp.value(kAXFocusedUIElementAttribute)
                    return focus?.value(kAXWindowAttribute)
                },
                windows: { axApp.value(kAXWindowsAttribute) ?? [] },
                usable: { element in
                    let role: String? = element.value(kAXRoleAttribute)
                    let minimized: Bool? = element.value(kAXMinimizedAttribute)
                    return role == kAXWindowRole as String && minimized != true
                },
                visible: { element in
                    let target = WindowTarget(element: element, app: app)
                    guard let frame = target.frame, !frame.isEmpty,
                          NSScreen.screens.contains(where: { $0.axFrame.intersects(frame) })
                    else { return false }
                    var resizable = DarwinBoolean(false)
                    return AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString,
                                                          &resizable) == .success && resizable.boolValue
                }
            )
            return window.map { WindowTarget(element: $0, app: app) }
        }
        if let target = resolve() { return target }

        // Chromium apps may defer exposing their accessibility tree until requested.
        let id = app.bundleIdentifier ?? ""
        if ["com.openai.codex", "com.openai.chat", "com.anthropic.claudefordesktop"].contains(id) {
            AXUIElementSetAttributeValue(axApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            if let target = resolve() { return target }
        }
        log.notice("No accessible window for \(id, privacy: .public)")
        return nil
    }

    var title: String? {
        let title: String? = element.value(kAXTitleAttribute)
        return title?.isEmpty == false ? title : nil
    }

    /// Frame in Accessibility coordinates: origin at the top-left of the primary display.
    var frame: CGRect? {
        guard let position: AXValue = element.value(kAXPositionAttribute),
              let size: AXValue = element.value(kAXSizeAttribute)
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        AXValueGetValue(position, .cgPoint, &origin)
        AXValueGetValue(size, .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }

    /// The display holding most of the window.
    var screen: NSScreen? {
        guard let frame else { return NSScreen.main }
        return NSScreen.screen(overlappingAX: frame)
    }

    func setFrame(_ target: CGRect) {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        // Apps with "enhanced user interface" on (set by VoiceOver and some utilities) animate
        // every frame change and can end up in the wrong place; switch it off while moving.
        let enhanced: Bool? = axApp.value("AXEnhancedUserInterface")
        if enhanced == true {
            AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse)
        }
        defer {
            if enhanced == true {
                AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            }
        }

        // Size, move, then size again: a window can't grow past the screen edge from its old
        // position, and some apps clamp size against the display they are on.
        let a = setSize(target.size)
        let b = setPosition(target.origin)
        let c = setSize(target.size)
        log.notice("setFrame \(String(describing: target), privacy: .public) results=\(a.rawValue),\(b.rawValue),\(c.rawValue) now=\(String(describing: frame), privacy: .public)")
    }

    @discardableResult
    private func setPosition(_ point: CGPoint) -> AXError {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return .failure }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
    }

    @discardableResult
    private func setSize(_ size: CGSize) -> AXError {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return .failure }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
    }
}

private extension AXUIElement {
    func value<T>(_ attribute: String) -> T? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &raw) == .success, let raw else {
            return nil
        }
        return raw as? T
    }
}

// MARK: - Coordinate spaces

extension NSScreen {
    private static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.maxY ?? 0
    }

    /// Converts a Cocoa rect (bottom-left origin) to Accessibility space (top-left origin).
    static func axRect(fromCocoa rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Converts an Accessibility rect back to Cocoa space; the conversion is its own inverse.
    static func cocoaRect(fromAX rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    var axFrame: CGRect { Self.axRect(fromCocoa: frame) }
    var axVisibleFrame: CGRect { Self.axRect(fromCocoa: visibleFrame) }

    static func screen(overlappingAX rect: CGRect) -> NSScreen? {
        let best = screens.max { a, b in
            a.axFrame.intersection(rect).area < b.axFrame.intersection(rect).area
        }
        if let best, !best.axFrame.intersection(rect).isNull { return best }
        return NSScreen.main
    }

    /// The next display, left to right, wrapping around.
    var next: NSScreen {
        let ordered = NSScreen.screens.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
        guard let index = ordered.firstIndex(of: self), ordered.count > 1 else { return self }
        return ordered[(index + 1) % ordered.count]
    }

    /// The display under the mouse pointer.
    static var underMouse: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }
}

extension CGRect {
    fileprivate var area: CGFloat { isNull ? 0 : width * height }

    /// Equal within a few points; apps round or clamp sizes they're given.
    func isClose(to other: CGRect, tolerance: CGFloat = 4) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}
