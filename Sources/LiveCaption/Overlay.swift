import SwiftUI

struct Overlay: View {
  let session: Session
  @State private var hover = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.accessibilityReduceTransparency) private var opaque

  var body: some View {
    GeometryReader { frame in
      let font = NSFont.monospacedSystemFont(ofSize: session.size, weight: .medium)
      let lines = Self.tail(session.caption, font: font, width: frame.size.width - 64)
      let opacity = opaque ? 1 : session.opacity
      VStack(spacing: 6) {
        if hover { controls.transition(.opacity) }
        Group {
          if lines.isEmpty {
            HStack(spacing: 8) {
              Image(systemName: "captions.bubble.fill")
              Text(session.hint)
            }.font(.mono(14, .medium))
          } else {
            Text(verbatim: lines)
              .font(Font(font))
              .multilineTextAlignment(.center).lineSpacing(3)
              .fixedSize(horizontal: false, vertical: true)
              .onChange(of: lines, initial: true) { _, _ in session.displayedCaption(lines) }
          }
        }
        .shadow(color: .white.opacity(max(0, 1 - opacity * 1.5)), radius: 1)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .panel(opacity: opacity, floating: true)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
      }
      .foregroundStyle(Color.ink)
      .contentShape(Rectangle())
      .onHover { value in
        withAnimation(reduced ? nil : .quint(0.12)) { hover = value }
      }
      .padding(10)
      .frame(width: frame.size.width, height: frame.size.height, alignment: .bottom)
    }
  }

  private var controls: some View {
    HStack(spacing: 2) {
      ToolButton(title: "Smaller text", icon: "textformat.size.smaller", iconOnly: true) {
        session.size = max(16, session.size - 2)
      }.disabled(session.size <= 16).help("Smaller text")
      ToolButton(title: "Larger text", icon: "textformat.size.larger", iconOnly: true) {
        session.size = min(52, session.size + 2)
      }.disabled(session.size >= 52).help("Larger text")
      ToolButton(title: "Caption settings", icon: "slider.horizontal.3", iconOnly: true) {
        session.adjusting = true
        session.showWindow()
      }.help("Caption settings")
      Rectangle().fill(Color.rule).frame(width: 1, height: 16).padding(.horizontal, 5)
      Button {
        session.stop()
      } label: {
        Image(systemName: "stop.fill").font(.system(size: 11))
          .foregroundStyle(.white).frame(width: 26, height: 26)
          .background(Color.ink, in: Circle())
      }.buttonStyle(Press()).accessibilityLabel("Stop captions").help("Stop captions")
    }
    .padding(.leading, 3).padding(.trailing, 7).padding(.vertical, 2)
    .panel(floating: true)
  }

  // Use the same font for line breaking and drawing so large text keeps the latest words.
  static func tail(_ text: String, font: NSFont, width: Double) -> String {
    let string = String(text.suffix(600)).replacingOccurrences(of: "\n", with: " ")
    let attributed = NSAttributedString(string: string, attributes: [.font: font])
    let typesetter = CTTypesetterCreateWithAttributedString(attributed)
    var start = 0
    var lines: [String] = []
    while start < attributed.length {
      let count = CTTypesetterSuggestLineBreak(typesetter, start, width)
      guard count > 0 else { break }
      let line = (string as NSString).substring(with: NSRange(location: start, length: count))
      lines.append(line.trimmingCharacters(in: .whitespaces))
      start += count
    }
    return lines.suffix(3).joined(separator: "\n")
  }
}
