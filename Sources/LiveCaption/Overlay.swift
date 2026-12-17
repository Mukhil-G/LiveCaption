import SwiftUI

struct Overlay: View {
  let session: Session
  @State private var hover = false
  @Environment(\.accessibilityReduceMotion) var reduced

  var body: some View {
    GeometryReader { frame in
      let size = session.size
      let lines = Self.tail(session.caption, size: size, width: frame.size.width - 54)
      VStack(spacing: 6) {
        if hover {
          HStack(spacing: 16) {
            Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").foregroundStyle(
              Color.white)
            Text(session.status).foregroundStyle(Color.white)
            Button {
              session.size = max(16, size - 2)
            } label: {
              Image(systemName: "textformat.size.smaller")
            }.help("Smaller text")
            Button {
              session.size = min(52, size + 2)
            } label: {
              Image(systemName: "textformat.size.larger")
            }.help("Larger text")
            Button {
              session.adjusting = true
              session.showWindow()
            } label: {
              Image(systemName: "slider.horizontal.3")
            }.help("Caption settings")
            Button {
              session.stop()
            } label: {
              Label("Stop", systemImage: "stop.fill")
            }
          }
          .buttonStyle(Press()).font(.mono(13))
          .padding(.horizontal, 16).padding(.vertical, 9)
          .background(Color.ink, in: .rect(cornerRadius: 9))
          .transition(.opacity)
        }
        Group {
          if lines.isEmpty {
            HStack(spacing: 10) {
              Image(systemName: "waveform").foregroundStyle(Color.white)
              Text(session.hint)
            }.font(.system(size: 16, weight: .medium))
          } else {
            Text(lines)
              .onChange(of: lines, initial: true) { _, _ in session.displayedCaption(lines) }
              .font(.system(size: size, weight: .semibold))
              .multilineTextAlignment(.center).lineSpacing(3)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .padding(.horizontal, 19).padding(.vertical, 10)
        .background(.black.opacity(session.opacity), in: .rect(cornerRadius: 8))
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
      }
      .foregroundStyle(.white)
      .contentShape(Rectangle())
      .onHover { hover = $0 }
      .animation(reduced ? nil : .quint(hover ? 0.18 : 0.12), value: hover)
      .frame(width: frame.size.width, height: frame.size.height, alignment: .bottom)
    }
  }

  // Lay out complete lines, retaining the newest words even in long segments.
  static func tail(_ text: String, size: Double, width: Double) -> String {
    let string = String(text.suffix(600)).replacingOccurrences(of: "\n", with: " ")
    let attributed = NSAttributedString(
      string: string,
      attributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)])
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
