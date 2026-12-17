import CaptionCore
import SwiftUI

struct Dashboard: View {
  @Bindable var session: Session
  @State private var copied = false
  @State private var confirmClear = false

  var body: some View {
    VStack(spacing: 10) {
      titleBar
      HStack(spacing: 24) {
        Group {
          if session.adjusting { settings } else { AudioMeter(session: session) }
        }
        .frame(width: 244, height: 158)
        .background(Color.stock, in: .rect(cornerRadius: 10))
        transport
      }
      .padding(15).frame(width: 480).panel()
      toolbar
      if let message = session.message {
        Text(message).font(.mono(12)).fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled).padding(12).frame(width: 480, alignment: .leading).panel()
      }
      if session.hasTranscript { transcript }
    }
    .padding(.horizontal, 15).padding(.top, 10).padding(.bottom, 15)
    .font(.mono()).foregroundStyle(Color.ink).tint(Color.ink)
    .background(Color(white: 0.925).gesture(WindowDragGesture()))
    .preferredColorScheme(.light)
    .task {
      while !Task.isCancelled {
        await session.refresh()
        try? await Task.sleep(for: .seconds(5))
      }
    }
  }

  private var titleBar: some View {
    HStack(spacing: 4) {
      Button {
        session.showAbout()
      } label: {
        HStack(spacing: 8) {
          Image(systemName: "captions.bubble.fill").font(.system(size: 16))
          Text("LiveCaption").font(.mono(15, .semibold))
        }
      }.help("About LiveCaption")
      Spacer()
      HStack(spacing: 6) {
        Circle().fill(session.connected ? Color.ink : Color.gray).frame(width: 6, height: 6)
        Text(session.connected ? "Hex ready" : "Hex offline")
      }.font(.mono(11)).foregroundStyle(Color.muted).padding(.trailing, 12)
      Button {
        session.minimizeWindow()
      } label: {
        Image(systemName: "minus").frame(width: 26, height: 26).contentShape(Rectangle())
      }.accessibilityLabel("Minimize").help("Minimize")
      Button {
        session.dismissWindow()
      } label: {
        Image(systemName: "xmark").frame(width: 26, height: 26).contentShape(Rectangle())
      }.accessibilityLabel("Close window").help("Keep LiveCaption in the menu bar")
    }.font(.system(size: 12)).buttonStyle(Press()).padding(.leading, 5).frame(width: 480)
      .background(Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()))
  }

  private var transport: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 6) {
        Circle().fill(Color.ink).frame(width: 5, height: 5)
        Text(session.active ? session.status : "System audio")
      }
      .font(.mono(11, .medium)).padding(.vertical, 4).padding(.horizontal, 8)
      .background(Color.stock, in: Capsule())
      .help(session.active ? session.engine : "Playback from all apps on this Mac")
      SessionClock(seconds: session.elapsed).padding(.top, 10)
      Spacer()
      Button {
        if session.active {
          session.stop()
        } else if session.connected {
          session.start()
        } else {
          openHex()
        }
      } label: {
        HStack(spacing: 12) {
          Image(
            systemName: session.active
              ? "stop.fill" : session.connected ? "play.fill" : "arrow.up.right"
          )
          .font(.system(size: 17, weight: .medium)).foregroundStyle(Color.white)
          .offset(x: session.active ? 0 : 1)
          .frame(width: 48, height: 48)
          .background(Color.ink, in: Circle())
          .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
          .padding(5).background(Color.stock, in: Circle())
          VStack(alignment: .leading, spacing: 4) {
            Text(actionName).font(.mono(13, .medium)).fixedSize()
            HStack(spacing: 3) {
              Image(systemName: "command")
              Image(systemName: "return")
            }.font(.system(size: 10)).foregroundStyle(Color.muted)
          }
        }.contentShape(Rectangle())
      }.buttonStyle(Press()).keyboardShortcut(.return, modifiers: .command)
        .accessibilityLabel(actionName)
        .help(
          session.active
            ? "End this caption session"
            : session.connected
              ? "Caption system audio" : "Open Hex to enable captions")
    }.frame(width: 180, height: 149, alignment: .leading)
  }

  private var toolbar: some View {
    HStack(spacing: 0) {
      ToolButton(
        title: session.connected ? "Sample" : "Reconnect",
        icon: session.connected ? "play.circle" : "arrow.clockwise"
      ) {
        if session.connected { session.start(demo: true) } else { Task { await session.refresh() } }
      }
      .disabled(session.active)
      .help(session.connected ? "Try a silent sample" : "Check the connection to Hex")
      divider
      Setting(title: "Save transcript", enabled: $session.saveTranscript)
        .keyboardShortcut("s", modifiers: [.command, .shift])
        .disabled(session.active).frame(maxWidth: .infinity)
        .help("Off clears text on stop. On asks where to save this session after stopping.")
      divider
      ToolButton(
        title: session.adjusting ? "Done" : "Settings",
        icon: session.adjusting ? "checkmark" : "slider.horizontal.3"
      ) {
        session.adjusting.toggle()
      }.keyboardShortcut(",", modifiers: .command)
        .accessibilityValue(session.adjusting ? "Expanded" : "Collapsed")
    }.padding(.horizontal, 6).frame(width: 480, height: 48).font(.mono(12)).panel()
  }

  private var divider: some View { Rectangle().fill(Color.rule).frame(width: 1, height: 18) }

  private var settings: some View {
    VStack(spacing: 3) {
      HStack(spacing: 20) {
        Dial(title: "Text size", value: $session.size, range: 16...52, step: 2, unit: " pt")
        Dial(title: "Background", value: $session.opacity, range: 0.2...1, step: 0.02, unit: "%")
      }
      Setting(title: "Fast previews", enabled: $session.fastEnabled).font(.mono(12))
        .disabled(session.active)
        .help("Parakeet Unified English only. Uses more energy and memory.")
    }
  }

  private var actionName: String {
    switch session.phase {
    case .idle: session.connected ? "Start captions" : "Open Hex"
    case .preparing: "Cancel"
    case .live: "Stop captions"
    case .finishing: "Cancel finish"
    }
  }

  private func openHex() {
    if let hex = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "anomaly.hex") {
      NSWorkspace.shared.open(hex)
    } else {
      NSWorkspace.shared.open(URL(string: "https://anoma.ly/hex/")!)
    }
  }

  private var transcript: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 17) {
        let status = session.savedName.map { "Saved · " + $0 } ?? "Unsaved transcript"
        Text(status).lineLimit(1).truncationMode(.middle).foregroundStyle(Color.muted).help(status)
        Spacer()
        Button(copied ? "Copied" : "Copy") {
          NSPasteboard.general.clearContents()
          copied = NSPasteboard.general.setString(session.transcript.text, forType: .string)
        }.task(id: copied) {
          if copied {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
          }
        }
        Menu("Export") {
          ForEach(Transcript.Format.allCases, id: \.self) { format in
            Button(format.rawValue.uppercased() + "…") { session.save(format) }
              .disabled(format != .txt && session.transcript.segments.isEmpty)
          }
        }.menuStyle(.borderlessButton).fixedSize()
        Button("Clear") { confirmClear = true }.confirmationDialog(
          "Clear this transcript?", isPresented: $confirmClear
        ) {
          Button("Clear from LiveCaption", role: .destructive) { session.clearTranscript() }
        } message: {
          Text("Files you saved will stay on disk.")
        }
      }.buttonStyle(Press()).font(.mono(12))
      Rectangle().stroke(style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
        .foregroundStyle(Color.rule).frame(height: 1)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 6) {
          ForEach(session.transcript.segments) { segment in
            Text(segment.text).textSelection(.enabled)
          }
          Text(session.transcript.draft).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.frame(height: 100)
    }.padding(16).frame(width: 480).panel()
  }
}

extension View {
  fileprivate func panel() -> some View {
    background {
      RoundedRectangle(cornerRadius: 15).fill(Color.white)
        .shadow(color: .black.opacity(0.04), radius: 2, y: 1)
    }
  }
}
