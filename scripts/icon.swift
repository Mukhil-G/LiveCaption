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
    // A caption bubble with two rows of the dashboard's dot-matrix display.
    ink.setFill()
    let bubble = NSBezierPath(
      roundedRect: NSRect(x: 196, y: 315, width: 632, height: 452),
      xRadius: 110, yRadius: 110)
    bubble.move(to: CGPoint(x: 319, y: 348))
    bubble.line(to: CGPoint(x: 319, y: 222))
    bubble.line(to: CGPoint(x: 507, y: 348))
    bubble.close()
    bubble.fill()
    NSColor.white.setFill()
    for (row, columns) in [(0, [0, 1, 2, 4, 5, 6, 7, 8]), (1, [0, 1, 2, 3, 4, 6, 7, 8])] {
      for column in columns {
        let dot = NSRect(x: 285 + 52 * column, y: 568 - row * 92, width: 38, height: 38)
        NSBezierPath(ovalIn: dot).fill()
      }
    }
    let suffix = scale == 1 ? "" : "@2x"
    let name = "icon_\(side)x\(side)\(suffix).png"
    try rep.representation(using: .png, properties: [:])!.write(to: directory.appending(path: name))
  }
}
