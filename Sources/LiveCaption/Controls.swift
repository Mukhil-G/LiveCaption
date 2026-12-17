import SwiftUI

extension Color {
  static let ink = Color(white: 0.10)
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

struct Press: ButtonStyle {
  @Environment(\.isEnabled) var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(enabled ? configuration.isPressed ? 0.6 : 1 : 0.45)
  }
}

struct Setting: View {
  let title: String
  @Binding var enabled: Bool
  @Environment(\.accessibilityReduceMotion) var reduced

  var body: some View {
    Button {
      enabled.toggle()
    } label: {
      HStack(spacing: 10) {
        Text(title)
        ZStack(alignment: .leading) {
          Capsule().fill(Color.ink.opacity(enabled ? 1 : 0.16)).frame(width: 30, height: 18)
          Circle().fill(Color.white).frame(width: 14, height: 14)
            .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
            .offset(x: enabled ? 14 : 2)
            .animation(reduced ? nil : .quint(0.13), value: enabled)
        }.frame(width: 30)
      }.frame(height: 32).contentShape(Rectangle())
    }.buttonStyle(Press())
      .accessibilityLabel(title).accessibilityValue(enabled ? "On" : "Off")
      .accessibilityAddTraits(enabled ? .isSelected : [])
  }
}

struct ToolButton: View {
  let title: String
  let icon: String
  var iconOnly = false
  let action: () -> Void
  @State private var hover = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: icon).font(.system(size: 14)).frame(width: 16)
        if !iconOnly { Text(title) }
      }
      .padding(.horizontal, 8).frame(height: 32)
      .background(Color.ink.opacity(hover ? 0.055 : 0), in: .rect(cornerRadius: 8))
      .contentShape(Rectangle())
    }.buttonStyle(Press()).onHover { hover = $0 }.accessibilityLabel(title)
  }
}

extension View {
  func panel(opacity: Double = 1, floating: Bool = false) -> some View {
    background {
      if opacity > 0 {
        let shape = RoundedRectangle(cornerRadius: 15)
        shape.fill(Color.white.opacity(opacity))
          .overlay { if floating { shape.strokeBorder(Color.rule) } }
          .shadow(color: .black.opacity(floating ? 0.16 : 0.04), radius: floating ? 5 : 2, y: 1)
      }
    }
  }
}
