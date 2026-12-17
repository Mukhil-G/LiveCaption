import SwiftUI

extension Color {
  static let ink = Color(white: 0.10)
  static let paper = Color.white
  static let muted = Color(white: 0.38)
  static let rule = Color.ink.opacity(0.13)
  static let stock = Color(white: 0.957)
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
  @Environment(\.isEnabled) var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(enabled ? configuration.isPressed ? 0.62 : 1 : 0.47)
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
      HStack(spacing: 7) {
        Text(title).font(.mono(18, .medium))
        Arrow(extended: hover || focus)
      }
      .padding(.horizontal, 9).padding(.vertical, 5)
      .foregroundStyle(Color.paper)
      .background(Color.ink)

      .animation(
        reduced || focus ? nil : .timingCurve(0.19, 1, 0.22, 1, duration: 0.12), value: hover
      )
      .frame(height: 44).contentShape(Rectangle())
    }
    .buttonStyle(Press()).focused($focus).onHover { hover = $0 }
    .keyboardShortcut(.return, modifiers: .command)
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
        Text(enabled ? "On" : "Off").foregroundStyle(Color.muted).font(.mono(13)).transaction {
          $0.animation = nil
        }
        ZStack(alignment: .leading) {
          RoundedRectangle(cornerRadius: 3).fill(Color.ink.opacity(enabled ? 1 : 0.15)).frame(
            width: 32, height: 16)
          RoundedRectangle(cornerRadius: 1).fill(Color.white).frame(width: 12, height: 12).offset(
            x: enabled ? 18 : 2
          )
          .animation(
            reduced || NSApp.currentEvent?.type == .keyDown ? nil : .quint(0.13), value: enabled)
        }.frame(width: 32)
      }.frame(height: 34).background(Color.ink.opacity(hover ? 0.055 : 0)).contentShape(Rectangle())
    }.buttonStyle(Press()).onHover { hover = $0 }
      .accessibilityLabel(title).accessibilityValue(enabled ? "On" : "Off")
      .accessibilityAddTraits(enabled ? .isSelected : [])
  }
}

// Native slider interaction with direct value tracking and a responsive scale.
// https://microinteractions.dev/edge-aware-tooltip/
struct Scale: View {
  let title: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  let step: Double
  let suffix: String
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
            Rectangle().fill(Color.muted)
              .frame(width: 1, height: 7)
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
          .overlay {
            if focus { Rectangle().stroke(Color.ink, lineWidth: 1).allowsHitTesting(false) }
          }
      }.frame(height: 44)
    }
  }
}
