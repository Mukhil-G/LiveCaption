import SwiftUI

// Elapsed time uses the same seven rows on every digit. The colon occupies
// a single column, so the readout stays fixed across second boundaries.
struct SessionClock: View {
  let seconds: Int
  private static let digits: [[Int]] = [
    [14, 17, 17, 17, 17, 17, 14], [4, 12, 4, 4, 4, 4, 14],
    [14, 17, 1, 2, 4, 8, 31], [30, 1, 1, 14, 1, 1, 30],
    [2, 6, 10, 18, 31, 2, 2], [31, 16, 16, 30, 1, 1, 30],
    [14, 16, 16, 30, 17, 17, 14], [31, 1, 2, 4, 8, 8, 8],
    [14, 17, 17, 14, 17, 17, 14], [14, 17, 17, 15, 1, 1, 14],
  ]

  var body: some View {
    let time = String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    Canvas { context, size in
      let pitch = min(size.height / 9, size.width / CGFloat(time.count * 7 - 8))
      var x = 0.0
      for character in time {
        let digit = character.wholeNumberValue
        let cols = digit == nil ? 1 : 5
        let tile = CGRect(x: x, y: 0, width: pitch * CGFloat(cols) + pitch * 1.6, height: pitch * 9)
        if digit != nil {
          context.fill(Path(roundedRect: tile, cornerRadius: 4), with: .color(.stock))
        }
        for row in 0..<7 {
          for col in 0..<cols {
            let lit =
              digit.map { Self.digits[$0][row] & (16 >> col) != 0 } ?? (row == 2 || row == 4)
            if digit == nil && !lit { continue }
            let center = CGPoint(x: x + (1.3 + Double(col)) * pitch, y: (1.5 + Double(row)) * pitch)
            let radius = (lit ? 0.395 : 0.26) * pitch
            let dot = CGRect(
              x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: dot), with: .color(lit ? .ink : .ink.opacity(0.07)))
          }
        }
        x += pitch * CGFloat(cols + 2)
      }
    }
    .frame(width: 144, height: 27)
    .accessibilityElement(children: .ignore)
    .accessibilityAddTraits(.isStaticText)
    .accessibilityLabel("Elapsed time").accessibilityValue(time)
  }
}

// Both controls support direct adjustment, keys, and accessibility sliders.
struct Dial: View {
  let title: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  let step: Double
  let unit: String
  @State private var initial: Double?
  @FocusState private var focus: Bool

  private func set(_ proposed: Double) {
    value = max(range.lowerBound, min(range.upperBound, (proposed / step).rounded() * step))
  }

  var body: some View {
    let span = range.upperBound - range.lowerBound
    let position = (value - range.lowerBound) / span
    let label = "\(Int((value * (unit == "%" ? 100 : 1)).rounded()))\(unit)"
    VStack(spacing: 1) {
      Text(title).font(.mono(11)).foregroundStyle(Color.muted)
      ZStack {
        Canvas { context, size in
          for i in 0...30 {
            let t = Double(i) / 30
            let angle = (-0.75 + t * 1.5) * Double.pi
            let p = CGPoint(
              x: size.width / 2 + 29 * sin(angle), y: size.height / 2 - 29 * cos(angle))
            context.fill(
              Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)),
              with: .color(.ink.opacity(t <= position ? 1 : 0.16)))
          }
        }
        Circle().fill(Color.ink).frame(width: 42, height: 42).shadow(
          color: .black.opacity(0.18), radius: 3, y: 2)
        Circle().fill(.white).frame(width: 5, height: 5).offset(y: -14)
          .rotationEffect(.degrees(-135 + 270 * position))
      }.frame(width: 64, height: 64)
      HStack(spacing: 0) {
        Button {
          set(value - step)
        } label: {
          Image(systemName: "minus").frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .accessibilityLabel("Decrease " + title)
        Text(label).font(.mono(12, .medium)).frame(width: 46)
        Button {
          set(value + step)
        } label: {
          Image(systemName: "plus").frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .accessibilityLabel("Increase " + title)
      }.font(.system(size: 10)).buttonStyle(Press())
    }
    .contentShape(Rectangle())
    .simultaneousGesture(
      DragGesture(minimumDistance: 3).onChanged { event in
        if initial == nil { initial = value }
        focus = true
        set((initial ?? value) + span * (event.translation.width - event.translation.height) / 140)
      }.onEnded { _ in initial = nil }
    )
    .focusable(true, interactions: .edit).focused($focus).focusEffectDisabled()
    .onKeyPress(keys: [.leftArrow, .downArrow, .rightArrow, .upArrow, .home, .end]) { event in
      switch event.key {
      case .home: set(range.lowerBound)
      case .end: set(range.upperBound)
      case .leftArrow, .downArrow: set(value - step)
      default: set(value + step)
      }
      return .handled
    }
    .accessibilityRepresentation {
      Slider(value: $value, in: range, step: step) { Text(title) }.accessibilityValue(label)
    }
    .overlay {
      if focus { RoundedRectangle(cornerRadius: 7).stroke(Color.muted).allowsHitTesting(false) }
    }
    .help("Drag up or right to increase. Use the arrow keys for fine adjustments.")
  }
}
