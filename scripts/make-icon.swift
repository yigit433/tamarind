// Draws the app and menu bar icons: swift scripts/make-icon.swift
import AppKit

let assets = "App/Tamarind/Assets.xcassets"

/// A tamarind pod: a curved row of overlapping bulges, in a 100 × 100 space.
func pod(scale: CGFloat = 1) -> [CGRect] {
    [(24, 66, 13), (33, 49, 15), (48, 38, 16), (65, 36, 14.5), (79, 44, 11)].map { x, y, r in
        CGRect(x: x - r * scale, y: y - r * scale, width: 2 * r * scale, height: 2 * r * scale)
    }
}

func stem() -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 22, y: 74))
    path.curve(to: NSPoint(x: 30, y: 90), controlPoint1: NSPoint(x: 20, y: 82), controlPoint2: NSPoint(x: 24, y: 88))
    path.lineWidth = 5
    path.lineCapStyle = .round
    return path
}

func drawAppIcon() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 10, y: 10, width: 80, height: 80), xRadius: 18, yRadius: 18)
    NSGradient(starting: NSColor(srgbRed: 0.99, green: 0.86, blue: 0.62, alpha: 1),
               ending: NSColor(srgbRed: 0.93, green: 0.62, blue: 0.30, alpha: 1))!.draw(in: tile, angle: -90)
    let fit = NSAffineTransform()
    fit.translateX(by: 20, yBy: 17)
    fit.scale(by: 0.6)
    fit.concat()
    NSColor(srgbRed: 0.33, green: 0.45, blue: 0.20, alpha: 1).setStroke()
    stem().stroke()
    NSColor(srgbRed: 0.42, green: 0.22, blue: 0.11, alpha: 1).setFill()
    pod().forEach { NSBezierPath(ovalIn: $0).fill() }
    NSColor(srgbRed: 0.62, green: 0.36, blue: 0.19, alpha: 1).setFill()
    pod(scale: 0.5).forEach { NSBezierPath(ovalIn: $0.offsetBy(dx: -1.5, dy: 2)).fill() }
}

for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 100)
    scale.concat()
    drawAppIcon()
    try bitmap.representation(using: .png, properties: [:])!
        .write(to: URL(filePath: "\(assets)/AppIcon.appiconset/icon_\(pixels).png"))
}

var box = CGRect(x: 0, y: 0, width: 18, height: 18)
let pdf = CGContext(URL(filePath: "\(assets)/MenuBarIcon.imageset/menubar.pdf") as CFURL, mediaBox: &box, nil)!
pdf.beginPDFPage(nil)
NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: false)
pdf.scaleBy(x: 0.18, y: 0.18)
NSColor.black.set()
stem().stroke()
pod().forEach { NSBezierPath(ovalIn: $0).fill() }
pdf.endPDFPage()
pdf.closePDF()
