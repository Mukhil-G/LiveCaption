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
    let base = NSBezierPath(
      roundedRect: NSRect(x: 88, y: 88, width: 848, height: 848),
      xRadius: 190, yRadius: 190)
    let navy = NSColor(srgbRed: 0.025, green: 0.068, blue: 0.12, alpha: 1)
    let ocean = NSColor(srgbRed: 0.09, green: 0.27, blue: 0.32, alpha: 1)
    NSGradient(starting: navy, ending: ocean)!.draw(in: base, angle: 80)
    let bubble = NSBezierPath(
      roundedRect: NSRect(x: 200, y: 318, width: 624, height: 426),
      xRadius: 111, yRadius: 111)
    bubble.move(to: CGPoint(x: 324, y: 338))
    bubble.line(to: CGPoint(x: 324, y: 225))
    bubble.curve(
      to: CGPoint(x: 348, y: 214), controlPoint1: CGPoint(x: 324, y: 211),
      controlPoint2: CGPoint(x: 336, y: 203))
    bubble.line(to: CGPoint(x: 493, y: 338))
    bubble.close()
    let mint = NSColor(srgbRed: 0.31, green: 0.93, blue: 0.78, alpha: 1)
    NSGradient(starting: mint, ending: .white)!.draw(in: bubble, angle: 83)
    navy.setFill()
    for (x, y, w) in [(280, 543, 162), (472, 543, 272), (280, 431, 284), (594, 431, 150)] {
      NSBezierPath(
        roundedRect: NSRect(x: x, y: y, width: w, height: 56),
        xRadius: 28, yRadius: 28
      ).fill()
    }
    let suffix = scale == 1 ? "" : "@2x"
    let name = "icon_\(side)x\(side)\(suffix).png"
    try rep.representation(using: .png, properties: [:])!.write(to: directory.appending(path: name))
  }
}
