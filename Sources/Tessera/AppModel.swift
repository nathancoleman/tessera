import AppKit
import Combine
import ServiceManagement
import SwiftUI
@_exported import TesseraCore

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
        } else {
            settings = AppSettings()
        }
    }

    func start() {
        registerHotKeys()
        if !isTrusted {
            Accessibility.requestAccess()
            watchTrust()
        }
    }

    // MARK: Actions

    func showOverlay() {
        guard ensureTrusted() else { return }
        overlay.toggle(model: self)
    }

    func apply(_ shortcut: Shortcut) {
        guard ensureTrusted(), let window = WindowTarget.focused() else {
            NSSound.beep()
            return
        }
        place(window, selection: shortcut.selection, grid: shortcut.grid)
    }

    func place(_ window: WindowTarget, selection: GridSelection, grid: GridSize, on screen: NSScreen? = nil) {
        guard let screen = screen ?? window.screen else { return }
        let frame = GridGeometry.frame(
            for: selection,
            in: grid,
            bounds: screen.axVisibleFrame,
            gap: settings.gap
        )
        window.setFrame(frame)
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
