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
    let ink = NSColor(srgbRed: 0.193, green: 0.24, blue: 0.292, alpha: 1)
    let paper = NSColor(srgbRed: 0.996, green: 0.996, blue: 0.989, alpha: 1)
    let base = NSBezierPath(
      roundedRect: NSRect(x: 94, y: 94, width: 836, height: 836),
      xRadius: 150, yRadius: 150)
    ink.setFill()
    base.fill()
    paper.setFill()
    NSRect(x: 198, y: 300, width: 628, height: 424).fill()
    ink.setStroke()
    let coil = NSBezierPath()
    coil.lineWidth = n < 64 ? 22 : 9
    let steps = n < 64 ? 4 : 8
    let step = 424.0 / Double(steps)
    for i in 0..<steps {
      let y = 300.0 + Double(i) * step
      coil.move(to: NSPoint(x: 352, y: y))
      coil.curve(
        to: NSPoint(x: 352, y: y + step),
        controlPoint1: NSPoint(x: 156, y: y), controlPoint2: NSPoint(x: 156, y: y + step))
      coil.line(to: NSPoint(x: 198, y: y))
    }
    coil.stroke()
    ink.setFill()
    NSRect(x: 346, y: 300, width: 11, height: 424).fill()
    for (x, y, width) in [(416, 543, 123), (571, 543, 195), (416, 422, 225), (673, 422, 93)] {
      NSRect(x: x, y: y, width: width, height: 60).fill()
    }
    let suffix = scale == 1 ? "" : "@2x"
    let name = "icon_\(side)x\(side)\(suffix).png"
    try rep.representation(using: .png, properties: [:])!.write(to: directory.appending(path: name))
  }
}
