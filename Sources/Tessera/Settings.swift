import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func show(model: AppModel) {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView().environmentObject(model))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Tessera Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.setContentSize(CGSize(width: 720, height: 520))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

private enum Pane: String, CaseIterable, Identifiable {
    case general = "General"
    case shortcuts = "Shortcuts"
    case about = "About"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "square.grid.3x3.topleft.filled"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    @State private var pane: Pane = .general

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: $pane) { pane in
                Label(pane.rawValue, systemImage: pane.symbol)
                    .tag(pane)
            }
            .navigationSplitViewColumnWidth(170)
        } detail: {
            switch pane {
            case .general: GeneralPane()
            case .shortcuts: ShortcutsPane()
            case .about: AboutPane()
            }
        }
        .frame(minWidth: 720, minHeight: 520)
    }
}

// MARK: - General

private struct GeneralPane: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                HStack {
                    Image(systemName: model.isTrusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(model.isTrusted ? .green : .orange)
                        .font(.title2)
                    VStack(alignment: .leading) {
                        Text(model.isTrusted ? "Accessibility access granted" : "Accessibility access needed")
                        Text("Tessera moves and resizes other apps' windows through the Accessibility API.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !model.isTrusted {
                        Button("Open Settings") { Accessibility.requestAccess() }
                    }
                }
            } header: {
                Text("Permissions")
            }

            Section("Grid") {
                HotKeyRow(title: "Show grid", hotKey: $model.settings.overlayHotKey)
                Stepper(value: $model.settings.overlayGrid.columns, in: GridSize.range) {
                    LabeledContent("Columns", value: "\(model.settings.overlayGrid.columns)")
                }
                Stepper(value: $model.settings.overlayGrid.rows, in: GridSize.range) {
                    LabeledContent("Rows", value: "\(model.settings.overlayGrid.rows)")
                }
                Toggle("Preview placement on screen", isOn: $model.settings.showsPreview)
                Toggle("Repeat a shortcut to move the window to the next display", isOn: $model.settings.cyclesDisplays)
            }

            Section {
                LabeledContent("Window gap") {
                    HStack {
                        Slider(value: $model.settings.gap, in: 0...40, step: 1)
                            .frame(width: 200)
                        Text("\(Int(model.settings.gap)) pt")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            } header: {
                Text("Layout")
            } footer: {
                Text("Space left between arranged windows and around the screen edges.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Open Tessera at login", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
            }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
    }
}

// MARK: - Shortcuts

private struct ShortcutsPane: View {
    @EnvironmentObject private var model: AppModel
    @State private var selectedID: Shortcut.ID?
    @State private var confirmReset = false
    @State private var confirmImport = false
    @State private var importFailed = false

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(selection: $selectedID) {
                    ForEach(model.settings.shortcuts) { shortcut in
                        HStack(spacing: 8) {
                            GridGlyph(grid: shortcut.grid, selection: shortcut.selection)
                                .frame(width: 24, height: 16)
                            Text(shortcut.name.isEmpty ? "Untitled" : shortcut.name)
                            Spacer()
                            if let key = shortcut.hotKey {
                                Text(key.displayString)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tag(shortcut.id)
                    }
                    .onMove { model.settings.shortcuts.move(fromOffsets: $0, toOffset: $1) }
                }
                Divider()
                HStack(spacing: 2) {
                    Button(action: add) { Image(systemName: "plus").frame(width: 22, height: 18) }
                        .help("Add shortcut")
                    Button(action: remove) { Image(systemName: "minus").frame(width: 22, height: 18) }
                        .disabled(selectedID == nil)
                        .help("Remove shortcut")
                    Spacer()
                    Menu("More") {
                        Button("Import from Divvy…") { confirmImport = true }
                        Button("Restore Defaults…") { confirmReset = true }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .controlSize(.small)
                }
                .buttonStyle(.borderless)
                .padding(6)
            }
            .frame(minWidth: 220, idealWidth: 240, maxWidth: 300)

            Group {
                if let index = model.settings.shortcuts.firstIndex(where: { $0.id == selectedID }) {
                    ShortcutEditor(shortcut: $model.settings.shortcuts[index])
                } else {
                    ContentUnavailableView(
                        "No Shortcut Selected",
                        systemImage: "square.grid.3x3.topleft.filled",
                        description: Text("Pick a shortcut to edit it, or add a new one with +.")
                    )
                }
            }
            .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Shortcuts")
        .onAppear { selectedID = selectedID ?? model.settings.shortcuts.first?.id }
        .confirmationDialog("Restore the default shortcuts?", isPresented: $confirmReset) {
            Button("Restore Defaults", role: .destructive) {
                model.settings.shortcuts = AppSettings.defaultShortcuts
                selectedID = model.settings.shortcuts.first?.id
            }
        } message: {
            Text("Your own shortcuts will be replaced.")
        }
        .confirmationDialog("Import shortcuts from Divvy?", isPresented: $confirmImport) {
            Button("Import", role: .destructive) {
                if model.importFromDivvy() {
                    selectedID = model.settings.shortcuts.first?.id
                } else {
                    importFailed = true
                }
            }
        } message: {
            Text("Your shortcuts and grid hot key will be replaced with Divvy's.")
        }
        .alert("No Divvy shortcuts found", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Divvy hasn't saved any shortcuts for this user.")
        }
    }

    private func add() {
        let grid = model.settings.overlayGrid
        let shortcut = Shortcut(name: "New Shortcut", grid: grid, selection: .all(grid))
        model.settings.shortcuts.append(shortcut)
        selectedID = shortcut.id
    }

    private func remove() {
        guard let index = model.settings.shortcuts.firstIndex(where: { $0.id == selectedID }) else { return }
        model.settings.shortcuts.remove(at: index)
        let next = min(index, model.settings.shortcuts.count - 1)
        selectedID = next >= 0 ? model.settings.shortcuts[next].id : nil
    }
}

private struct ShortcutEditor: View {
    @Binding var shortcut: Shortcut

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $shortcut.name)
                HotKeyRow(title: "Hot key", hotKey: $shortcut.hotKey)
            }
            Section {
                Stepper(value: gridBinding(\.columns), in: GridSize.range) {
                    LabeledContent("Columns", value: "\(shortcut.grid.columns)")
                }
                Stepper(value: gridBinding(\.rows), in: GridSize.range) {
                    LabeledContent("Rows", value: "\(shortcut.grid.rows)")
                }
                GridSelectorView(
                    grid: shortcut.grid,
                    selection: Binding(
                        get: { shortcut.selection },
                        set: { if let s = $0 { shortcut.selection = s } }
                    )
                )
                .aspectRatio(16.0 / 10.0, contentMode: .fit)
                .padding(.vertical, 6)
            } header: {
                Text("Placement")
            } footer: {
                Text("Drag across the grid to choose where the window goes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    /// Changing the grid keeps the selection covering the same part of the screen.
    private func gridBinding(_ keyPath: WritableKeyPath<GridSize, Int>) -> Binding<Int> {
        Binding(
            get: { shortcut.grid[keyPath: keyPath] },
            set: { value in
                var grid = shortcut.grid
                grid[keyPath: keyPath] = value
                shortcut.selection = shortcut.selection.rescaled(from: shortcut.grid, to: grid)
                shortcut.grid = grid
            }
        )
    }
}

// MARK: - About

private struct AboutPane: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Tessera")
                .font(.largeTitle.weight(.semibold))
            Text("Version \(version)")
                .foregroundStyle(.secondary)
            Text("Arrange windows by dragging across a grid, or with your own keyboard shortcuts.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 360)
            Link("github.com/nathancoleman/tessera", destination: URL(string: "https://github.com/nathancoleman/tessera")!)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("About")
    }
}

// MARK: - Hot key recording

struct HotKeyRow: View {
    let title: String
    @Binding var hotKey: HotKey?

    var body: some View {
        LabeledContent(title) {
            HotKeyRecorder(hotKey: $hotKey)
        }
    }
}

struct HotKeyRecorder: View {
    @Binding var hotKey: HotKey?
    @EnvironmentObject private var model: AppModel
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 4) {
            Button(action: toggle) {
                Text(label)
                    .font(.body.monospaced())
                    .frame(minWidth: 120)
                    .foregroundStyle(isRecording ? Color.accentColor : (hotKey == nil ? .secondary : .primary))
            }
            .buttonStyle(.bordered)

            if hotKey != nil, !isRecording {
                Button {
                    hotKey = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Clear")
            }
        }
        .onDisappear(perform: stop)
    }

    private var label: String {
        if isRecording { return "Type shortcut…" }
        return hotKey?.displayString ?? "Record Shortcut"
    }

    private func toggle() {
        isRecording ? stop() : start()
    }

    private func start() {
        isRecording = true
        model.isRecordingHotKey = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53, flags.isEmpty { // Escape cancels
                stop()
                return nil
            }
            if event.keyCode == 51, flags.isEmpty { // Delete clears
                hotKey = nil
                stop()
                return nil
            }
            let candidate = HotKey(keyCode: event.keyCode, flags: flags)
            if candidate.isValid {
                hotKey = candidate
                stop()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        if isRecording {
            isRecording = false
            model.isRecordingHotKey = false
        }
    }
}
