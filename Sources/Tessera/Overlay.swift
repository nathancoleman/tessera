import AppKit
import SwiftUI

/// State shared between the overlay panel and its SwiftUI content.
@MainActor
final class OverlayState: ObservableObject {
    @Published var target: WindowTarget?
    @Published var screen: NSScreen?
    @Published var grid: GridSize
    @Published var selection: GridSelection?

    init(grid: GridSize) {
        self.grid = grid
    }
}

@MainActor
final class OverlayController: NSObject, NSWindowDelegate {
    private var panel: OverlayPanel?
    private var preview: PreviewWindow?
    private var state: OverlayState?
    private var clickMonitor: Any?
    private weak var model: AppModel?

    var isVisible: Bool { panel?.isVisible == true }

    func toggle(model: AppModel) {
        if isVisible {
            close()
        } else {
            show(model: model)
        }
    }

    func show(model: AppModel) {
        self.model = model
        let target = WindowTarget.focused()
        let screen = target?.screen ?? NSScreen.underMouse ?? NSScreen.main
        log.notice("overlay target=\(target?.app.bundleIdentifier ?? "none", privacy: .public) frame=\(String(describing: target?.frame), privacy: .public)")
        guard let screen else { return }

        let state = OverlayState(grid: model.settings.overlayGrid)
        state.target = target
        state.screen = screen
        self.state = state

        let content = OverlayView(
            state: state,
            onCommit: { [weak self] selection in self?.commit(selection) },
            onPreview: { [weak self] selection in
                guard let self, let state = self.state else { return }
                self.updatePreview(selection, grid: state.grid)
            },
            onPreviewShortcut: { [weak self] shortcut in
                guard let self, let state = self.state else { return }
                if let shortcut {
                    self.updatePreview(shortcut.selection, grid: shortcut.grid)
                } else {
                    self.updatePreview(state.selection, grid: state.grid)
                }
            },
            onShortcut: { [weak self] shortcut in
                guard let self, let model = self.model else { return }
                self.apply(shortcut, model: model)
            },
            onGridChange: { [weak self] grid in self?.model?.settings.overlayGrid = grid },
            onSettings: { [weak self] in self?.model?.showSettings() },
            onClose: { [weak self] in self?.close() }
        )
        .environmentObject(model)

        let panel = OverlayPanel(content: content)
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.close() }

        let size = panel.contentView?.fittingSize ?? CGSize(width: 480, height: 420)
        let visible = screen.visibleFrame
        panel.setFrame(
            CGRect(
                x: visible.midX - size.width / 2,
                y: visible.midY - size.height / 2,
                width: size.width,
                height: size.height
            ),
            display: true
        )
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        log.notice("overlay shown frame=\(String(describing: panel.frame), privacy: .public) key=\(panel.isKeyWindow, privacy: .public)")
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1
        }
        self.panel = panel

        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
    }

    func close() {
        if panel != nil { log.notice("overlay close") }
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }
        preview?.orderOut(nil)
        preview = nil
        guard let panel else { return }
        self.panel = nil
        state = nil
        panel.delegate = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }

    /// Applies a shortcut to the overlay's window, on the overlay's display.
    func apply(_ shortcut: Shortcut, model: AppModel) {
        guard let target = state?.target else {
            NSSound.beep()
            return
        }
        model.place(target, selection: shortcut.selection, grid: shortcut.grid, on: state?.screen)
        close()
    }

    private func commit(_ selection: GridSelection) {
        log.notice("overlay commit \(String(describing: selection), privacy: .public)")
        guard let state, let target = state.target, let model else {
            NSSound.beep()
            return
        }
        model.place(target, selection: selection, grid: state.grid, on: state.screen)
        close()
    }

    private func updatePreview(_ selection: GridSelection?, grid: GridSize) {
        guard let model, model.settings.showsPreview,
              let state, let screen = state.screen, let selection
        else {
            preview?.orderOut(nil)
            return
        }
        let ax = GridGeometry.frame(for: selection, in: grid, bounds: screen.axVisibleFrame, gap: model.settings.gap)
        let frame = NSScreen.cocoaRect(fromAX: ax)
        let preview = self.preview ?? PreviewWindow()
        self.preview = preview
        if preview.isVisible {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                preview.animator().setFrame(frame, display: true)
            }
        } else {
            preview.setFrame(frame, display: true)
            if let panel { preview.order(.below, relativeTo: panel.windowNumber) } else { preview.orderFront(nil) }
        }
    }

    nonisolated func windowDidResignKey(_ notification: Notification) {
        Task { @MainActor in
            // Opening Settings from the overlay moves focus on purpose; anything else dismisses.
            if self.isVisible { self.close() }
        }
    }
}

// MARK: - Windows

final class OverlayPanel: NSPanel {
    var onCancel: (() -> Void)?

    init<Content: View>(content: Content) {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 480, height: 420),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .modalPanel
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = .roundedMask(radius: 20)

        let hosting = NSHostingView(rootView: content)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effect.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        contentView = effect
        effect.layoutSubtreeIfNeeded()
        setContentSize(hosting.fittingSize)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onCancel?()
        } else {
            super.keyDown(with: event)
        }
    }
}

/// The translucent rectangle showing where the window will land.
final class PreviewWindow: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        contentView = NSHostingView(rootView: PreviewShape())
    }

    private struct PreviewShape: View {
        var body: some View {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.accentColor.opacity(0.16))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 3)
                )
                .padding(2)
        }
    }
}

private extension NSImage {
    /// A stretchable rounded-rect mask for NSVisualEffectView.
    static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: CGSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

// MARK: - Content

struct OverlayView: View {
    @ObservedObject var state: OverlayState
    @EnvironmentObject private var model: AppModel

    var onCommit: (GridSelection) -> Void
    var onPreview: (GridSelection?) -> Void
    var onPreviewShortcut: (Shortcut?) -> Void
    var onShortcut: (Shortcut) -> Void
    var onGridChange: (GridSize) -> Void
    var onSettings: () -> Void
    var onClose: () -> Void

    private let gridWidth: CGFloat = 440

    private var gridHeight: CGFloat {
        guard let frame = state.screen?.visibleFrame, frame.width > 0 else { return gridWidth * 0.62 }
        return (gridWidth * frame.height / frame.width).rounded()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            GridSelectorView(
                grid: state.grid,
                selection: Binding(
                    get: { state.selection },
                    set: { state.selection = $0; onPreview($0) }
                ),
                isEnabled: state.target != nil,
                onCommit: onCommit
            )
            .frame(width: gridWidth, height: gridHeight)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )

            if !model.settings.shortcuts.isEmpty {
                shortcuts
            }

            HStack {
                Text(state.target == nil
                     ? "Focus a window first, then open the grid."
                     : "Drag across the grid to place the window · Esc to dismiss")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.borderless)
                .help("Settings")
            }
        }
        .padding(18)
        .frame(width: gridWidth + 16 + 36)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if let icon = state.target?.app.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 30, height: 30)
            } else {
                Image(systemName: "macwindow")
                    .font(.system(size: 22))
                    .frame(width: 30, height: 30)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(state.target?.app.localizedName ?? "No window")
                    .font(.headline)
                if let title = state.target?.title {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 12)
            gridSizeControl
        }
    }

    private var gridSizeControl: some View {
        HStack(spacing: 6) {
            dimensionMenu(value: state.grid.columns, symbol: "arrow.left.and.right") {
                setGrid(GridSize(columns: $0, rows: state.grid.rows))
            }
            Text("×").foregroundStyle(.secondary)
            dimensionMenu(value: state.grid.rows, symbol: "arrow.up.and.down") {
                setGrid(GridSize(columns: state.grid.columns, rows: $0))
            }
        }
        .font(.callout.monospacedDigit())
    }

    private func dimensionMenu(value: Int, symbol: String, set: @escaping (Int) -> Void) -> some View {
        Menu {
            ForEach(GridSize.range, id: \.self) { n in
                Button("\(n)") { set(n) }
            }
        } label: {
            Label("\(value)", systemImage: symbol)
                .labelStyle(.titleOnly)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func setGrid(_ grid: GridSize) {
        if let selection = state.selection {
            state.selection = selection.rescaled(from: state.grid, to: grid)
        }
        state.grid = grid
        onPreview(state.selection)
        onGridChange(grid)
    }

    private var shortcuts: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(model.settings.shortcuts) { shortcut in
                Button { onShortcut(shortcut) } label: {
                    HStack(spacing: 8) {
                        GridGlyph(grid: shortcut.grid, selection: shortcut.selection)
                            .frame(width: 22, height: 15)
                        Text(shortcut.name)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let key = shortcut.hotKey {
                            Text(key.displayString)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ChipButtonStyle())
                .disabled(state.target == nil)
                .onHover { inside in
                    onPreviewShortcut(inside ? shortcut : nil)
                }
            }
        }
    }
}

private struct ChipButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : hovering ? 0.11 : 0.06))
            )
            .onHover { hovering = $0 }
    }
}
