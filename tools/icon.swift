import AppKit

// Draws the Keelson mark of the phone app (a hull's cross-section in white with the keelson as a saffron line) on a
// rounded sea-green square, as a 1024-pixel PNG. Usage: icon <output.png>
let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let inset: CGFloat = 100
let tile = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
NSColor(srgbRed: 0x0D / 255.0, green: 0x58 / 255.0, blue: 0x61 / 255.0, alpha: 1).setFill()
NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185).fill()
// The phone's 108-unit drawing; its 66-unit safe zone fills the tile.
let scale = tile.width / 72
func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
    return NSPoint(x: tile.minX + (x - 18) * scale, y: tile.maxY - (y - 18) * scale)
}
let hull = NSBezierPath()
hull.move(to: point(29, 38))
hull.curve(to: point(54, 79), controlPoint1: point(30, 60), controlPoint2: point(40, 74))
hull.curve(to: point(79, 38), controlPoint1: point(68, 74), controlPoint2: point(78, 60))
hull.lineWidth = 4 * scale
hull.lineCapStyle = .round
hull.lineJoinStyle = .round
NSColor.white.setStroke()
hull.stroke()
let beam = NSBezierPath()
beam.move(to: point(33, 46))
beam.line(to: point(75, 46))
beam.lineWidth = 2.6 * scale
beam.lineCapStyle = .round
beam.stroke()
let keelson = NSBezierPath()
keelson.move(to: point(54, 34))
keelson.line(to: point(54, 66))
keelson.lineWidth = 7 * scale
keelson.lineCapStyle = .round
NSColor(srgbRed: 0xF2 / 255.0, green: 0xA3 / 255.0, blue: 0x3A / 255.0, alpha: 1).setStroke()
keelson.stroke()
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
