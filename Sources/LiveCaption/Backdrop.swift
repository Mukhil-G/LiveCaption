import SwiftUI

struct Backdrop: View {
  var body: some View {
    Canvas { ctx, size in
      let w = size.width
      let h = size.height
      let area = Path(CGRect(origin: .zero, size: size))
      ctx.fill(
        area,
        with: .linearGradient(
          Gradient(colors: [
            Color(red: 0.035, green: 0.09, blue: 0.18),
            Color(red: 0.09, green: 0.32, blue: 0.44),
            Color(red: 0.53, green: 0.82, blue: 0.78),
          ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.74)))
      let moon = CGPoint(x: w * 0.73, y: h * 0.27)
      ctx.fill(
        area,
        with: .radialGradient(
          Gradient(colors: [
            Color.mint.opacity(0.45), .clear,
          ]), center: moon, startRadius: 6, endRadius: 112))
      func rand(_ seed: Int) -> Double {
        let n = sin(Double(seed) * 389.29 + 2) * 4138.51
        return n - floor(n)
      }
      for i in 1...145 {
        let r = rand(i) * 1.4
        let star = CGRect(x: w * rand(i + 203), y: h * 0.45 * rand(i + 500), width: r, height: r)
        ctx.fill(Path(ellipseIn: star), with: .color(.white.opacity(rand(i + 750) * 0.9)))
      }
      ctx.fill(
        Path(ellipseIn: CGRect(x: moon.x - 16, y: moon.y - 16, width: 32, height: 32)),
        with: .color(Color(red: 0.96, green: 1, blue: 0.92)))
      let ridges: [[Double]] = [
        [0.42, 0.35, 0.46, 0.28, 0.38, 0.44, 0.53, 0.40, 0.31, 0.42, 0.46, 0.55, 0.39, 0.36],
        [0.39, 0.46, 0.54, 0.60, 0.54, 0.47, 0.59, 0.63, 0.55, 0.61, 0.53, 0.42, 0.32, 0.38],
        [0.43, 0.51, 0.58, 0.65, 0.69, 0.71, 0.76, 0.71, 0.67, 0.63, 0.58, 0.50, 0.46, 0.44],
        [0.56, 0.61, 0.72, 0.75, 0.82, 0.83, 0.86, 0.88, 0.83, 0.79, 0.76, 0.66, 0.60, 0.52],
      ]
      for (layer, points) in ridges.enumerated() {
        var ridge = Path()
        ridge.move(to: CGPoint(x: 0, y: h))
        for x in 0...Int(w) {
          let index = Double(x) / w * Double(points.count - 1)
          let l = min(Int(index), points.count - 2)
          let t = index - Double(l)
          let edge = points[l] * (1 - t) + points[l + 1] * t
          let noise = sin(Double(x) * 0.22) * 1.5 + rand(x + layer) * 3
          let y = h * edge + noise
          ridge.addLine(to: CGPoint(x: CGFloat(x), y: y))
          if layer >= 2 && x.isMultiple(of: 3) {
            let scale = (rand(x + 100) * 0.8 + 0.2) * (layer == 3 ? 35.0 : 12.0)
            let cx = CGFloat(x)
            for j in 0...4 {
              let dy = scale * (1 - Double(j) * 0.21)
              let radius = scale * Double(j + 1) * 0.03
              ridge.addLine(to: CGPoint(x: cx - radius, y: y - dy + scale * 0.28))
              ridge.addLine(to: CGPoint(x: cx, y: y - dy))
              ridge.addLine(to: CGPoint(x: cx + radius, y: y - dy + scale * 0.28))
            }
          }
        }
        ridge.addLine(to: CGPoint(x: w, y: h))
        ridge.closeSubpath()
        let intensity = [0.49, 0.35, 0.23, 0.12][layer]
        let shade = Color(red: intensity * 0.19, green: intensity * 0.84, blue: intensity)
        ctx.fill(
          ridge,
          with: .linearGradient(
            Gradient(colors: [shade, shade.opacity(0.68)]),
            startPoint: CGPoint(x: 0, y: h * 0.5), endPoint: CGPoint(x: 0, y: h)))
      }
    }.drawingGroup()
  }
}
