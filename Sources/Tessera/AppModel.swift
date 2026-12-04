import AppKit
import Combine
import ServiceManagement
import SwiftUI
import os
@_exported import TesseraCore

let log = Logger(subsystem: "com.nathancoleman.tessera", category: "app")

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            save()
            registerHotKeys()
        }
    }

    @Published private(set) var isTrusted = Accessibility.isTrusted
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    /// While the settings window records a new hot key, global hot keys stay off so the
    /// keystroke reaches the recorder instead of moving a window.
    @Published var isRecordingHotKey = false {
        didSet { registerHotKeys() }
    }

    private let overlay = OverlayController()
    private let settingsWindow = SettingsWindowController()
    private var trustTimer: Timer?
    private static let defaultsKey = "settings.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = saved
        } else if let divvy = DivvyImport.fromPreferences() {
            // First launch with Divvy set up: start from its shortcuts.
            settings = AppSettings(importing: divvy)
        } else {
            settings = AppSettings()
        }
    }

    func start() {
        save()
        registerHotKeys()
        // `open -a Tessera --args --launch-at-login` turns on launch at login from a script.
        if CommandLine.arguments.contains("--launch-at-login") {
            setLaunchAtLogin(true)
        }
        if !isTrusted {
            Accessibility.requestAccess()
            watchTrust()
        }
    }

    // MARK: Actions

    func showOverlay() {
        log.notice("showOverlay trusted=\(Accessibility.isTrusted, privacy: .public)")
        guard ensureTrusted() else { return }
        overlay.toggle(model: self)
    }

    func apply(_ shortcut: Shortcut) {
        guard ensureTrusted(), let window = WindowTarget.focused() else {
            NSSound.beep()
            return
        }
        var screen = window.screen
        // Pressing a shortcut again with the window already in place sends it to the next display.
        if settings.cyclesDisplays, NSScreen.screens.count > 1,
           let current = screen, let frame = window.frame,
           frame.isClose(to: targetFrame(shortcut.selection, grid: shortcut.grid, on: current)) {
            screen = current.next
        }
        place(window, selection: shortcut.selection, grid: shortcut.grid, on: screen)
    }

    /// Replaces the shortcuts and grid hot key with the ones saved in Divvy.
    @discardableResult
    func importFromDivvy() -> Bool {
        guard let divvy = DivvyImport.fromPreferences(), !divvy.shortcuts.isEmpty else { return false }
        var updated = settings
        updated.shortcuts = divvy.shortcuts
        if let key = divvy.overlayHotKey { updated.overlayHotKey = key }
        if let cycling = divvy.cyclesDisplays { updated.cyclesDisplays = cycling }
        settings = updated
        return true
    }

    private func targetFrame(_ selection: GridSelection, grid: GridSize, on screen: NSScreen) -> CGRect {
        GridGeometry.frame(for: selection, in: grid, bounds: screen.axVisibleFrame, gap: settings.gap)
    }

    func place(_ window: WindowTarget, selection: GridSelection, grid: GridSize, on screen: NSScreen? = nil) {
        guard let screen = screen ?? window.screen else { return }
        window.setFrame(targetFrame(selection, grid: grid, on: screen))
    }

    func showSettings() {
        overlay.close()
        settingsWindow.show(model: self)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Tessera: launch at login change failed: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func resetToDefaults() {
        settings = AppSettings()
    }

    // MARK: Hot keys

    private func registerHotKeys() {
        let center = HotKeyCenter.shared
        center.unregisterAll()
        guard !isRecordingHotKey else { return }

        if let key = settings.overlayHotKey {
            center.register(key) { [weak self] in self?.showOverlay() }
        }
        for shortcut in settings.shortcuts {
            guard let key = shortcut.hotKey else { continue }
            let id = shortcut.id
            center.register(key) { [weak self] in
                guard let self, let current = self.settings.shortcuts.first(where: { $0.id == id }) else { return }
                if self.overlay.isVisible {
                    self.overlay.apply(current, model: self)
                } else {
                    self.apply(current)
                }
            }
        }
    }

    // MARK: Accessibility

    private func ensureTrusted() -> Bool {
        isTrusted = Accessibility.isTrusted
        if !isTrusted {
            Accessibility.requestAccess()
            watchTrust()
        }
        return isTrusted
    }

    private func watchTrust() {
        guard trustTimer == nil else { return }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                self.isTrusted = Accessibility.isTrusted
                if self.isTrusted {
                    timer.invalidate()
                    self.trustTimer = nil
                }
            }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
