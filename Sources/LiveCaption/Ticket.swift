import SwiftUI

// Keep the notch at the same height when more controls are disclosed.
private struct TicketEdge: Shape {
  func path(in rect: CGRect) -> Path {
    let w = rect.width
    let h = rect.height
    let y: CGFloat = 137
    var edge = Path()
    edge.move(to: CGPoint(x: 5, y: 0))
    func corner(_ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat, _ radius: CGFloat = 5) {
      edge.addArc(
        tangent1End: CGPoint(x: x, y: y),
        tangent2End: CGPoint(x: x + dx, y: y + dy), radius: radius)
    }
    corner(w, 0, 0, 10)
    corner(w, y, -10, 0)
    corner(w - 39, y, 0, 10, 8)
    corner(w - 39, y + 19, 10, 0, 8)
    corner(w, y + 19, 0, 10)
    corner(w, h, -10, 0)
    corner(0, h, 0, -10)
    corner(0, y + 19, 10, 0)
    corner(39, y + 19, 0, -10, 8)
    corner(39, y, -10, 0, 8)
    corner(0, y, 0, -10)
    corner(0, 0, 10, 0)
    edge.closeSubpath()
    return edge
  }
}

struct Ticket<Content: View>: View {
  @ViewBuilder var content: () -> Content

  var body: some View {
    content()
      .background {
        TicketEdge().fill(Color.stock)
          .overlay { TicketEdge().stroke(Color.black.opacity(0.035), lineWidth: 1) }
          .gesture(WindowDragGesture())
      }
  }
}

struct Signal: View {
  var body: some View {
    Canvas { context, _ in
      for (column, row, length) in [(0, 1, 1), (1, 0, 2), (3, 1, 1), (4, 0, 2), (6, 1, 1)] {
        let block = CGRect(x: column * 16, y: row * 16, width: length * 16, height: 16)
        context.fill(Path(roundedRect: block, cornerRadius: 1), with: .color(Color(white: 0.55)))
      }
    }
    .frame(width: 112, height: 32).accessibilityHidden(true)
  }
}

struct FooterLink: View {
  let title: String
  let action: () -> Void
  @State private var hover = false

  init(_ title: String, action: @escaping () -> Void) {
    self.title = title
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Text(title).font(.mono(13)).foregroundStyle(hover ? Color.indigo : Color.ink)
        .frame(width: 96, height: 40).contentShape(Rectangle())
    }.buttonStyle(Press()).onHover { hover = $0 }
  }
}
