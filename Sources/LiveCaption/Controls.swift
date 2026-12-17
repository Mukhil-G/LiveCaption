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
  let action: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Image(systemName: icon).frame(width: 16)
        Text(title)
      }.frame(width: 118, height: 34)
        .background(Color.ink.opacity(hover ? 0.055 : 0), in: .rect(cornerRadius: 8))
        .contentShape(Rectangle())
    }.buttonStyle(Press()).onHover { hover = $0 }
  }
}
