import AppKit

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"

let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

let rect = NSRect(x: 0, y: 0, width: size, height: size)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.09, green: 0.25, blue: 0.62, alpha: 1),
    NSColor(calibratedRed: 0.24, green: 0.56, blue: 0.95, alpha: 1),
    NSColor(calibratedRed: 1.00, green: 0.66, blue: 0.30, alpha: 1),
], atLocations: [0, 0.6, 1], colorSpace: .sRGB)!
gradient.draw(in: rect, angle: -90)

func symbol(_ name: String, pointSize: CGFloat, color: NSColor) -> NSImage? {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
}

func draw(_ img: NSImage?, in r: NSRect) {
    img?.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
}

if let sun = symbol("sun.max.fill", pointSize: 560, color: NSColor(calibratedRed: 1, green: 0.90, blue: 0.40, alpha: 1)) {
    draw(sun, in: NSRect(x: 230, y: 420, width: 560, height: 560))
}
if let cloud = symbol("cloud.fill", pointSize: 620, color: .white) {
    draw(cloud, in: NSRect(x: 180, y: 180, width: 680, height: 480))
}

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("render failed")
}
try png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
