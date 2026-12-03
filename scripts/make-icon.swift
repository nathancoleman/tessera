// Renders Resources/AppIcon.icns. Run with: swift scripts/make-icon.swift
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS icon grid: 824/1024 body with a soft shadow.
    let inset = size * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = body.width * 0.225
    let shape = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = size * 0.02
    shadow.shadowOffset = CGSize(width: 0, height: -size * 0.01)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(colors: [
        NSColor(red: 0.13, green: 0.16, blue: 0.32, alpha: 1),
        NSColor(red: 0.06, green: 0.07, blue: 0.15, alpha: 1),
    ])!.draw(in: shape, angle: -90)

    // A 3×3 mosaic; the top-left 2×2 block is merged and lit, like a placed window.
    let pad = body.width * 0.14
    let gap = body.width * 0.045
    let area = body.insetBy(dx: pad, dy: pad)
    let cell = (area.width - gap * 2) / 3
    func tile(col: Int, row: Int, cols: Int = 1, rows: Int = 1) -> CGRect {
        CGRect(
            x: area.minX + CGFloat(col) * (cell + gap),
            y: area.maxY - CGFloat(row + rows) * (cell + gap) + gap,
            width: CGFloat(cols) * cell + CGFloat(cols - 1) * gap,
            height: CGFloat(rows) * cell + CGFloat(rows - 1) * gap
        )
    }
    let tileRadius = cell * 0.22
    for (col, row) in [(2, 0), (2, 1), (0, 2), (1, 2), (2, 2)] {
        NSColor.white.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: tile(col: col, row: row), xRadius: tileRadius, yRadius: tileRadius).fill()
    }
    let hero = NSBezierPath(roundedRect: tile(col: 0, row: 0, cols: 2, rows: 2), xRadius: tileRadius, yRadius: tileRadius)
    NSGradient(colors: [
        NSColor(red: 0.42, green: 0.78, blue: 1.0, alpha: 1),
        NSColor(red: 0.47, green: 0.38, blue: 1.0, alpha: 1),
    ])!.draw(in: hero, angle: -45)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let out = root.appendingPathComponent("Resources/AppIcon.icns")
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "Wrote \(out.path)" : "iconutil failed")
