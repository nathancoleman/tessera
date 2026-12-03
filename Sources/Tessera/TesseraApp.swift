import AppKit
import SwiftUI

@main
struct TesseraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra("Tessera", systemImage: "square.grid.3x3.topleft.filled") {
            MenuContent()
                .environmentObject(model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            AppModel.shared.start()
        }
    }
}

private struct MenuContent: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if !model.isTrusted {
            Button("Grant Accessibility Access…") { Accessibility.requestAccess() }
            Divider()
        }

        Button(label("Arrange with Grid…", model.settings.overlayHotKey)) {
            model.showOverlay()
        }

        Divider()

        ForEach(model.settings.shortcuts) { shortcut in
            Button(label(shortcut.name, shortcut.hotKey)) {
                model.apply(shortcut)
            }
        }

        Divider()

        Button("Settings…") { model.showSettings() }
            .keyboardShortcut(",")
        Button("Quit Tessera") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func label(_ title: String, _ hotKey: HotKey?) -> String {
        guard let hotKey else { return title }
        return "\(title)\t\(hotKey.displayString)"
    }
}
