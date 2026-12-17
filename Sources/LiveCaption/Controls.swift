import SwiftUI

extension Color {
  static let ink = Color(red: 0.193, green: 0.24, blue: 0.292)
  static let paper = Color(red: 0.996, green: 0.996, blue: 0.989)
  static let muted = Color(red: 0.32, green: 0.374, blue: 0.432)
  static let rule = Color.ink.opacity(0.55)
}

extension Font {
  static func mono(_ size: CGFloat = 14, _ weight: Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .monospaced)
  }
}

extension Animation {
  static func quint(_ seconds: Double) -> Animation {
    .timingCurve(0.23, 1, 0.32, 1, duration: seconds)
  }
}

// The linework doubles as an input meter. Its resting state needs no timer.
struct Coil: View {
  let session: Session
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var y: CGFloat?

  var body: some View {
    Canvas { context, size in
      let rows = max(1, Int((size.height / 12).rounded()))
      let step = size.height / CGFloat(rows)
      let w = size.width
      for i in 0...rows {
        let top = CGFloat(i) * step
        let proximity = reduced ? 0 : max(0, 1 - abs((y ?? -100) - top) / 45)
        let audio = !reduced && session.active ? session.meter[i % session.meter.count] : 0
        let bend = step * (1 + proximity * 0.9 + audio * 1.2)
        var line = Path()
        line.move(to: CGPoint(x: w, y: top))
        line.addCurve(
          to: CGPoint(x: 0, y: top + bend * 0.54),
          control1: CGPoint(x: w * 0.63, y: top), control2: CGPoint(x: 1, y: top - 1))
        line.addCurve(
          to: CGPoint(x: w, y: top + step),
          control1: CGPoint(x: 0, y: top + bend), control2: CGPoint(x: w * 0.7, y: top + step))
        line.addLine(to: CGPoint(x: 0, y: top))
        context.stroke(line, with: .color(.ink), lineWidth: 0.73)
      }
    }
    .clipped().contentShape(Rectangle()).gesture(WindowDragGesture())
    .onContinuousHover { phase in
      if case .active(let p) = phase { y = p.y } else { y = nil }
    }.accessibilityHidden(true)
  }
}

// https://microinteractions.dev/chevron-morph/
struct Arrow: View {
  let extended: Bool
  var body: some View {
    ZStack(alignment: .leading) {
      Rectangle().frame(width: 14, height: 1.5)
        .scaleEffect(x: extended ? 1 : 0.5, anchor: .leading)
        .opacity(extended ? 1 : 0)
      Image(systemName: "chevron.right").font(.system(size: 13, weight: .medium))
        .offset(x: extended ? 8 : 6)
    }.frame(width: 19, height: 18).accessibilityHidden(true)
  }
}

struct Press: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) var reduced
  @Environment(\.isEnabled) var enabled
  let scale: Double
  init(_ scale: Double = 0.97) { self.scale = scale }
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(enabled ? configuration.isPressed ? 0.72 : 1 : 0.47)
      .scaleEffect(configuration.isPressed && !reduced ? scale : 1)
      .animation(reduced ? nil : .quint(0.16), value: configuration.isPressed)
  }
}

struct PrimaryAction: View {
  let title: String
  let action: () -> Void
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var hover = false
  @FocusState private var focus: Bool

  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Arrow(extended: hover || focus)
        Text(title).font(.mono(16, .medium)).tracking(0.6)
        Spacer()
        Image(systemName: "command").font(.system(size: 12))
        Image(systemName: "return").font(.system(size: 12)).padding(.leading, -8)
      }
      .padding(.horizontal, 17).frame(height: 48)
      .foregroundStyle(Color.paper)
      .background(Color.ink.brightness(hover || focus ? -0.09 : 0))
      .animation(
        reduced || focus ? nil : .timingCurve(0.19, 1, 0.22, 1, duration: 0.19), value: hover
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(Press(0.96)).focused($focus).onHover { hover = $0 }
    .keyboardShortcut(.return, modifiers: .command)
    .accessibilityLabel(title)
  }
}

// https://microinteractions.dev/text-swap/
struct Swap: View {
  let title: String
  let alternate: String
  let action: () -> Void
  @State private var hover = false
  @FocusState private var focus: Bool
  @Environment(\.accessibilityReduceMotion) var reduced

  var body: some View {
    let swap = hover || focus
    Button(action: action) {
      ZStack {
        Text(title)
          .opacity(swap ? 0 : 1).blur(radius: swap && !reduced ? 5 : 0)
          .offset(y: swap && !reduced ? 20 : 0)
        Text(alternate)
          .opacity(swap ? 1 : 0).blur(radius: !swap && !reduced ? 5 : 0)
          .offset(y: !swap && !reduced ? -20 : 0)
      }
      .animation(focus ? nil : .quint(reduced ? 0.15 : hover ? 0.22 : 0.16), value: hover)
      .clipped().frame(height: 36).contentShape(Rectangle())
    }
    .focused($focus).buttonStyle(Press()).onHover { hover = $0 }
    .accessibilityLabel(title)
  }
}

// https://microinteractions.dev/tab-indicator/ — one moving marker for the two states.
struct Setting: View {
  let title: String
  @Binding var enabled: Bool
  @State private var hover = false
  @Environment(\.accessibilityReduceMotion) var reduced

  var body: some View {
    Button {
      enabled.toggle()
    } label: {
      HStack(spacing: 10) {
        Text(title)
        Spacer()
        Text(enabled ? "ON" : "OFF").font(.mono(13, .medium)).transaction { $0.animation = nil }
        ZStack(alignment: .leading) {
          Rectangle().strokeBorder(Color.ink, lineWidth: 1).frame(width: 34, height: 18)
          Rectangle().fill(Color.ink).frame(width: 12, height: 12).offset(x: enabled ? 19 : 3)
            .animation(
              reduced || NSApp.currentEvent?.type == .keyDown ? nil : .quint(0.25), value: enabled)
        }.frame(width: 34)
      }.frame(height: 36).background(Color.ink.opacity(hover ? 0.055 : 0)).contentShape(Rectangle())
    }.buttonStyle(Press(1)).onHover { hover = $0 }
      .accessibilityLabel(title).accessibilityValue(enabled ? "On" : "Off")
      .accessibilityAddTraits(enabled ? .isSelected : [])
  }
}

// Native slider interaction with direct value tracking and a responsive scale.
// https://microinteractions.dev/edge-aware-tooltip/  https://microinteractions.dev/tick-rail/
struct Scale: View {
  let title: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  let step: Double
  let suffix: String
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var pointer: CGFloat?
  @FocusState private var focus: Bool

  var body: some View {
    let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
    let label = "\(Int((value * (suffix == "%" ? 100 : 1)).rounded()))\(suffix)"
    HStack {
      Text(title).frame(width: 118, alignment: .leading).accessibilityHidden(true)
      GeometryReader { geometry in
        let width = geometry.size.width
        let x = 12 + fraction * (width - 24)
        let count = Int(((range.upperBound - range.lowerBound) / step).rounded())
        ZStack(alignment: .topLeading) {
          ForEach(0...count, id: \.self) { index in
            let distance = abs((pointer ?? -100) - CGFloat(index))
            let weight = (1 + cos(.pi * min(1, distance / 3))) / 2
            Rectangle().fill(Color.muted)
              .frame(width: 1, height: 7 + weight * 8)
              .animation(reduced ? nil : .quint(0.16), value: pointer)
              .position(x: 12 + Double(index) / Double(count) * (width - 24), y: 32)
          }
          Rectangle().fill(Color.ink).frame(width: 4, height: 17).position(x: x, y: 32)
          Text(label).font(.mono(12, .medium)).frame(width: 50)
            .position(x: max(25, min(width - 25, x)), y: 11)
        }.frame(width: width, height: 44)
          .contentShape(Rectangle())
          .gesture(
            DragGesture(minimumDistance: 0).onChanged { event in
              let position = min(1, max(0, (event.location.x - 12) / max(1, width - 24)))
              value = min(
                range.upperBound, range.lowerBound + (position * Double(count)).rounded() * step)
              focus = true
            }
          )
          .focusable(true, interactions: .edit).focused($focus).focusEffectDisabled()
          .onKeyPress(keys: [.leftArrow, .downArrow, .rightArrow, .upArrow, .home, .end]) { event in
            switch event.key {
            case .home: value = range.lowerBound
            case .end: value = range.upperBound
            case .leftArrow, .downArrow: value = max(range.lowerBound, value - step)
            default: value = min(range.upperBound, value + step)
            }
            return .handled
          }
          .accessibilityRepresentation {
            Slider(value: $value, in: range, step: step) { Text(title) }.accessibilityValue(label)
          }
          .onContinuousHover { phase in
            if case .active(let point) = phase {
              pointer = (point.x - 12) / (width - 24) * CGFloat(count)
            } else {
              pointer = nil
            }
          }.overlay {
            if focus { Rectangle().stroke(Color.ink, lineWidth: 1).allowsHitTesting(false) }
          }
      }.frame(height: 44)
    }
  }
}
