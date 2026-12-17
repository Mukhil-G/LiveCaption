import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
for side in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = side * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: Double(n) / 1024, y: Double(n) / 1024)
    let ink = NSColor(white: 0.15, alpha: 1)
    let base = NSBezierPath(
      roundedRect: NSRect(x: 94, y: 94, width: 836, height: 836),
      xRadius: 150, yRadius: 150)
    NSColor(white: 0.96, alpha: 1).setFill()
    base.fill()
    NSColor(white: 0, alpha: 0.12).setStroke()
    base.lineWidth = 5
    base.stroke()
    ink.setFill()
    for (column, row, length) in [(0, 1, 1), (1, 0, 2), (3, 1, 1), (4, 0, 2), (6, 1, 1)] {
      let block = NSRect(x: 176 + column * 96, y: 512 - row * 96, width: length * 96, height: 96)
      NSBezierPath(roundedRect: block, xRadius: 5, yRadius: 5).fill()
    }
    // The small signal lamp echoes the connected state in the dashboard.
    NSColor(srgbRed: 0.49, green: 0.94, blue: 0.29, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 756, y: 728, width: 92, height: 92)).fill()
    let suffix = scale == 1 ? "" : "@2x"
    let name = "icon_\(side)x\(side)\(suffix).png"
    try rep.representation(using: .png, properties: [:])!.write(to: directory.appending(path: name))
  }
}
