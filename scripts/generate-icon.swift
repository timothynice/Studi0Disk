import AppKit
import Foundation
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let sizes: [(String, Int)] = [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)]
for (name, pixels) in sizes {
    let image = NSImage(size: NSSize(width: pixels, height: pixels))
    image.lockFocus()
    let scale = CGFloat(pixels) / 1024
    let ctx = NSGraphicsContext.current!.cgContext; ctx.scaleBy(x: scale, y: scale)
    // Studi0 family: slate tile, rounded white outline, yellow status detail.
    NSColor(calibratedRed: 62.0/255, green: 75.0/255, blue: 94.0/255, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 42, y: 42, width: 940, height: 940), xRadius: 210, yRadius: 210).fill()
    NSColor.white.setStroke()
    let disk = NSBezierPath(roundedRect: NSRect(x: 222, y: 222, width: 580, height: 580), xRadius: 100, yRadius: 100)
    disk.lineWidth = 46; disk.stroke()
    let partition = NSBezierPath(); partition.lineCapStyle = .round; partition.lineWidth = 32
    partition.move(to: NSPoint(x: 472, y: 248)); partition.line(to: NSPoint(x: 472, y: 778))
    partition.move(to: NSPoint(x: 494, y: 526)); partition.line(to: NSPoint(x: 778, y: 526)); partition.stroke()
    NSColor(calibratedRed: 1, green: 250.0/255, blue: 122.0/255, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 315, y: 602, width: 64, height: 64)).fill()
    image.unlockFocus()
    let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
    try bitmap.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("icon_\(name).png"))
}
