import CaptionCore
import SwiftUI

extension Color {
  static let sea = Color(red: 0.41, green: 0.93, blue: 0.79)
  static let ink = Color(red: 0.069, green: 0.077, blue: 0.092)
  static let muted = Color(white: 0.70)
}

struct Dashboard: View {
  @Bindable var session: Session
  @State private var copied = false
  @State private var history = false

  var body: some View {
    VStack(spacing: 18) {
      HStack(spacing: 9) {
        Image(systemName: "captions.bubble.fill")
          .font(.system(size: 24)).foregroundStyle(Color.sea)
        Text("LiveCaption").font(.system(size: 22, weight: .bold))
        Spacer()
        Circle().fill(session.connected ? Color.sea : .orange).frame(width: 7, height: 7)
        Text(session.status).font(.system(size: 12, weight: .medium))
      }
      if session.active || (history && !session.transcript.text.isEmpty) {
        transcript
      } else {
        ZStack(alignment: .bottom) {
          Backdrop()
          Text("The moon is rising over the mountains.")
            .font(.system(size: session.size * 0.68, weight: .semibold))
            .foregroundStyle(.white).multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(.black.opacity(session.opacity), in: .rect(cornerRadius: 8))
            .padding(18)
        }
        .frame(height: 186)
        .clipShape(.rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.10)))
        .accessibilityLabel("Caption preview")
      }
      if !session.active && !session.transcript.text.isEmpty {
        HStack {
          Button(history ? "Show preview" : "View transcript") { history.toggle() }
          Spacer()
          Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(session.transcript.text, forType: .string)
            copied = true
            Task {
              try? await Task.sleep(for: .seconds(2))
              copied = false
            }
          } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
          }
          Menu("Export") {
            ForEach(Transcript.Format.allCases, id: \.self) { format in
              Button(format.rawValue.uppercased() + "…") { session.save(format) }
                .disabled(format != .txt && session.transcript.segments.isEmpty)
            }
          }.fixedSize()
          Button {
            session.transcript = Transcript()
            history = false
          } label: {
            Image(systemName: "trash")
          }.help("Clear transcript")
        }
      }
      VStack(spacing: 12) {
        setting(
          "Text size", "textformat.size", "\(Int(session.size)) pt", $session.size, 16...52, 2)
        Divider()
        setting(
          "Background", "circle.lefthalf.filled", "\(Int((session.opacity*100).rounded()))%",
          $session.opacity, 0.2...1, 0.02)
        Divider()
        HStack(spacing: 10) {
          Image(systemName: "bolt.fill").frame(width: 22).foregroundStyle(Color.sea)
          VStack(alignment: .leading, spacing: 2) {
            Text("Fast previews").fontWeight(.medium)
            Text("Parakeet Unified English · Uses more memory and energy")
              .font(.caption).foregroundStyle(Color.muted)
          }
          Spacer()
          Toggle("Fast previews", isOn: $session.fastEnabled)
            .labelsHidden().toggleStyle(.switch).disabled(session.active)
        }
      }
      .padding(.horizontal, 16).padding(.vertical, 14)
      .background(.white.opacity(0.05), in: .rect(cornerRadius: 12))

      if let message = session.message {
        Text(message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
      }
      HStack(spacing: 12) {
        if !session.active {
          if session.connected {
            action("Try sample", "play.fill", primary: false) {
              session.start(demo: true)
            }.help("Send synthesized speech to Hex without capturing audio")
          } else {
            action("Open Hex", "arrow.up.right", primary: false) {
              if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "anomaly.hex")
              {
                NSWorkspace.shared.open(url)
              } else {
                NSWorkspace.shared.open(URL(string: "https://anoma.ly/hex/")!)
              }
            }
          }
        }
        action(
          session.active
            ? (session.phase == .finishing ? "Cancel finish" : "Stop captions") : "Start captions",
          session.active ? "stop.fill" : "waveform", primary: true
        ) {
          if session.active { session.stop() } else { session.start() }
        }.keyboardShortcut(.return, modifiers: .command)
      }
      Label(
        session.active
          ? "Drag the caption bar to move it. Hover for controls."
          : "System audio only · Processed locally by Hex",
        systemImage: session.active ? "hand.draw" : "lock.fill"
      )
      .font(.system(size: 12)).foregroundStyle(Color.muted)
    }
    .padding(.horizontal, 24).padding(.top, 38).padding(.bottom, 20)
    .frame(width: 508)
    .foregroundStyle(.white)
    .background(Color.ink.ignoresSafeArea())
    .tint(.sea)
    .preferredColorScheme(.dark)
    .onChange(of: session.phase) { _, phase in
      if phase == .idle { history = true }
    }
    .task {
      while !Task.isCancelled {
        await session.refresh()
        try? await Task.sleep(for: .seconds(5))
      }
    }
  }

  private func setting(
    _ title: String, _ icon: String, _ value: String, _ binding: Binding<Double>,
    _ range: ClosedRange<Double>, _ step: Double
  ) -> some View {
    HStack(spacing: 10) {
      Image(systemName: icon).frame(width: 22).foregroundStyle(Color.muted)
      Text(title).fontWeight(.medium).frame(width: 102, alignment: .leading)
      Slider(
        value: Binding(
          get: { binding.wrappedValue },
          set: {
            binding.wrappedValue = ($0 / step).rounded() * step
          }), in: range
      ).labelsHidden().accessibilityLabel(title)
      Text(value).monospacedDigit().foregroundStyle(Color.muted).frame(
        width: 50, alignment: .trailing)
    }
  }

  private func action(
    _ title: String, _ icon: String, primary: Bool,
    perform: @escaping () -> Void
  ) -> some View {
    Button(action: perform) {
      Label(title, systemImage: icon).font(.system(size: 14, weight: .semibold))
        .foregroundStyle(primary ? Color.ink : .white)
        .frame(maxWidth: primary ? .infinity : 146).frame(height: 44)
        .background(primary ? Color.sea : .white.opacity(0.09), in: .rect(cornerRadius: 11))
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
  }

  private var transcript: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(session.engine).lineLimit(1)
        Spacer()
        if session.active {
          HStack(spacing: 2) {
            ForEach(session.meter.indices, id: \.self) { i in
              Capsule().fill(Color.sea).frame(width: 2, height: 3 + session.meter[i] * 16)
            }
          }
        }
        Text(clockText(session.elapsed)).monospacedDigit()
      }.font(.caption).foregroundStyle(Color.muted).frame(height: 20)
      Divider()
      ScrollViewReader { reader in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 8) {
            ForEach(session.transcript.segments) { segment in
              HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(clockText(segment.startMs / 1000)).font(.caption.monospacedDigit())
                  .foregroundStyle(Color.muted)
                Text(segment.text).textSelection(.enabled)
              }
            }
            Text(session.displayDraft).foregroundStyle(Color.sea)
            if session.transcript.segments.isEmpty && session.displayDraft.isEmpty {
              Text(session.active ? session.hint : "No speech detected.").foregroundStyle(
                Color.muted)
            }
            Color.clear.frame(height: 1).id("end")
          }.font(.system(size: 15)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: session.displayDraft) { _, _ in reader.scrollTo("end", anchor: .bottom) }
      }
    }.padding(16).frame(height: 186)
      .background(.white.opacity(0.05), in: .rect(cornerRadius: 12))
  }
}

func clockText(_ seconds: Int) -> String {
  String(format: "%02d:%02d", seconds / 60, seconds % 60)
}
