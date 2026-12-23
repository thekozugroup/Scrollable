#!/usr/bin/env swift
// Run from the project root with a disposable working directory as the argument.
import AppKit

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

// Draw in a 1024 pt coordinate system with the origin at bottom left.
func paint(_ shape: NSBezierPath, from top: Int, to bottom: Int, depth: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    let offset = depth * NSGraphicsContext.current!.cgContext.ctm.a
    shadow.shadowBlurRadius = offset * 1.6
    shadow.shadowOffset = NSSize(width: 0, height: -offset)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.23)
    shadow.set()
    color(bottom).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(top), ending: color(bottom))!.draw(in: shape, angle: -90)
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSColor.white.withAlphaComponent(0.24).setStroke()
    shape.lineWidth = 4
    shape.stroke()
    NSGraphicsContext.restoreGraphicsState()
}

func artwork() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 186, yRadius: 186)
    paint(tile, from: 0xFFFEFC, to: 0xEFEAE7, depth: 13)
    tile.addClip()
    let pivot = NSPoint(x: 269, y: 271)
    for (angle, end, top, bottom) in [
        (0.0, 535.0, 0x1165FF, 0x1237D8),
        (29.0, 540.0, 0xBB58FF, 0x7D27D7),
        (53.0, 538.0, 0xFF788E, 0xFF405A)
    ] {
        var transform = AffineTransform()
        transform.translate(x: pivot.x, y: pivot.y)
        transform.rotate(byDegrees: -angle)
        let start = angle == 0 ? -58.0 : -30.0
        let card = NSBezierPath(roundedRect: NSRect(x: -60, y: start, width: 218, height: end - start),
                                xRadius: 58, yRadius: 58)
        card.transform(using: transform)
        NSGraphicsContext.saveGraphicsState()
        // The lower ends of the rotated swatches tuck behind the orange cover.
        if angle != 0 { NSRect(x: 223, y: 239, width: 620, height: 610).clip() }
        paint(card, from: top, to: bottom, depth: 10)
        NSGraphicsContext.restoreGraphicsState()
    }
    let front = NSBezierPath()
    front.move(to: NSPoint(x: 209, y: 271))
    front.curve(to: NSPoint(x: 257, y: 331), controlPoint1: NSPoint(x: 209, y: 300), controlPoint2: NSPoint(x: 228, y: 324))
    front.line(to: NSPoint(x: 737, y: 444))
    front.curve(to: NSPoint(x: 812, y: 385), controlPoint1: NSPoint(x: 776, y: 453), controlPoint2: NSPoint(x: 812, y: 425))
    front.line(to: NSPoint(x: 812, y: 271))
    front.curve(to: NSPoint(x: 752, y: 211), controlPoint1: NSPoint(x: 812, y: 238), controlPoint2: NSPoint(x: 785, y: 211))
    front.line(to: NSPoint(x: 269, y: 211))
    front.curve(to: NSPoint(x: 209, y: 271), controlPoint1: NSPoint(x: 236, y: 211), controlPoint2: NSPoint(x: 209, y: 238))
    front.close()
    paint(front, from: 0xFFAC27, to: 0xFF770C, depth: 14)
    let pin = NSBezierPath(ovalIn: NSRect(x: pivot.x - 32, y: pivot.y - 32, width: 64, height: 64))
    paint(pin, from: 0xFFFFFF, to: 0xFFF3DF, depth: 5)
}

guard CommandLine.arguments.count == 2 else { fatalError("Supply a temporary output directory") }
let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Palette.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        artwork()
        NSGraphicsContext.restoreGraphicsState()
        let filename = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(filename))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", folder.path, "-o", "mac/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
