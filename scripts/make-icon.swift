import AppKit

let output = CommandLine.arguments[1]
let image = NSImage(size: NSSize(width: 1024, height: 1024))
image.lockFocus()
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
let rect = NSRect(x: 65, y: 65, width: 894, height: 894)
let background = NSBezierPath(roundedRect: rect, xRadius: 206, yRadius: 206)
NSGradient(starting: NSColor(srgbRed: 0.53, green: 0.48, blue: 0.95, alpha: 1),
           ending: NSColor(srgbRed: 0.30, green: 0.26, blue: 0.66, alpha: 1))!.draw(in: background, angle: -65)
NSColor.white.withAlphaComponent(0.17).setStroke()
background.lineWidth = 3
background.stroke()
let heights: [CGFloat] = [136, 275, 415, 240, 130]
for (i, height) in heights.enumerated() {
    NSColor.white.withAlphaComponent(0.97).setFill()
    NSBezierPath(roundedRect: NSRect(x: 279 + CGFloat(i) * 96, y: 535 - height / 2, width: 48, height: height),
                 xRadius: 24, yRadius: 24).fill()
}
NSColor.white.withAlphaComponent(0.55).setFill()
NSBezierPath(roundedRect: NSRect(x: 370, y: 235, width: 284, height: 18), xRadius: 9, yRadius: 9).fill()
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
