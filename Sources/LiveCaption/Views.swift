import CaptionCore
import SwiftUI

struct Dashboard: View {
  @Bindable var session: Session
  @State private var expanded = false
  @State private var copied = false
  @State private var confirmClear = false
  @Environment(\.accessibilityReduceMotion) var reduced

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Circle().fill(Color.ink).frame(width: 8, height: 8)
          .opacity(session.connected ? 1 : 0.3).padding(.trailing, 9)
        Text(
          session.active
            ? session.status.uppercased() : session.connected ? "HEX READY" : "HEX OFFLINE")
        Spacer()
        Text(session.active ? clockText(session.elapsed) : "SYSTEM AUDIO").foregroundStyle(
          Color.muted)
      }
      .contentShape(Rectangle()).gesture(WindowDragGesture())
      .padding(.top, 22).padding(.bottom, 19)

      PrimaryAction(title: actionName) {
        if session.active {
          session.stop()
        } else if session.connected {
          session.start()
        } else {
          openHex()
        }
      }
      .help(
        session.active
          ? "End this caption session"
          : session.connected
            ? "Caption the audio playing on this Mac" : "Open Hex to enable captions")

      Setting(title: "SAVE TRANSCRIPT", enabled: $session.saveTranscript)
        .keyboardShortcut("s", modifiers: [.command, .shift])
        .disabled(session.active).padding(.top, 9)
        .help("Off clears captions on stop. On asks where to save a text file after this session.")
      if session.saveTranscript {
        Text(
          session.demo && session.active
            ? "Sample only. No file will be saved." : "Choose a file on stop. This session only."
        )
        .font(.mono(11)).foregroundStyle(Color.muted)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
      }
      if session.hasTranscript { transcript }
      if let message = session.message {
        Text(message).font(.mono(12)).foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(
            .vertical, 9)
      }
      rule.padding(.top, 10)
      HStack {
        if session.active {
          Text(session.engine.uppercased()).font(.mono(11)).lineLimit(1)
            .truncationMode(.middle).help(session.engine)
        } else if session.connected {
          Swap(title: "TRY SAMPLE", alternate: "PLAY DEMO") { session.start(demo: true) }
            .help("Transcribe a silent sample without capturing system audio")
        } else {
          Swap(title: "RECONNECT", alternate: "CHECK HEX") { Task { await session.refresh() } }
        }
        Spacer()
        Button {
          expanded.toggle()
        } label: {
          HStack(spacing: 8) {
            Text("SETTINGS")
            Image(systemName: "plus").font(.system(size: 13))
              .rotationEffect(.degrees(expanded ? 45 : 0))
              .animation(reduced ? nil : .quint(0.19), value: expanded)
          }.frame(height: 36).contentShape(Rectangle())
        }.buttonStyle(Press()).keyboardShortcut(",", modifiers: .command).accessibilityValue(
          expanded ? "Expanded" : "Collapsed")
      }.padding(.top, 5).padding(.bottom, 9)
      if expanded {
        rule
        VStack(spacing: 8) {
          Scale(title: "TEXT SIZE", value: $session.size, range: 16...52, step: 2, suffix: " PT")
          Scale(
            title: "BACKGROUND", value: $session.opacity, range: 0.2...1, step: 0.02, suffix: "%")
          Setting(title: "FAST PREVIEWS", enabled: $session.fastEnabled).disabled(session.active)
            .help("Parakeet Unified English only. Uses more energy and memory.")
        }.padding(.vertical, 12)
      }
    }
    .padding(.horizontal, 24).frame(width: 404)
    .padding(.leading, 78).padding(.trailing, 36)
    .overlay(alignment: .leading) {
      Coil(session: session).frame(width: 78)
        .overlay(alignment: .trailing) { Rectangle().fill(Color.rule).frame(width: 1) }
    }
    .overlay(alignment: .trailing) { spine }
    .overlay { Rectangle().strokeBorder(Color.ink, lineWidth: 1).allowsHitTesting(false) }
    .font(.mono()).foregroundStyle(Color.ink)
    .background(Color.paper).preferredColorScheme(.light)
    .task {
      while !Task.isCancelled {
        await session.refresh()
        try? await Task.sleep(for: .seconds(5))
      }
    }
  }

  private var rule: some View { Rectangle().fill(Color.rule).frame(height: 0.7) }

  private var spine: some View {
    VStack(spacing: 0) {
      Button {
        session.dismissWindow()
      } label: {
        Image(systemName: "xmark").frame(width: 36, height: 36).contentShape(Rectangle())
      }.accessibilityLabel("Close window").help("Close window and keep LiveCaption in the menu bar")
      rule
      Color.clear.overlay {
        Text("LIVECAPTION").tracking(1.6).fixedSize().rotationEffect(.degrees(90))
      }.contentShape(Rectangle()).gesture(WindowDragGesture())
      rule
      Button {
        session.minimizeWindow()
      } label: {
        Image(systemName: "minus").frame(width: 36, height: 36).contentShape(Rectangle())
      }.accessibilityLabel("Minimize").help("Minimize")
    }
    .buttonStyle(Press()).frame(width: 36)
    .overlay(alignment: .leading) { Rectangle().fill(Color.rule).frame(width: 1) }
  }

  private var actionName: String {
    switch session.phase {
    case .idle: session.connected ? "START CAPTIONS" : "OPEN HEX"
    case .preparing: "CANCEL"
    case .live: "STOP CAPTIONS"
    case .finishing: "CANCEL FINISH"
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
    VStack(alignment: .leading, spacing: 8) {
      rule
      Text(session.savedName.map { "Saved · " + $0 } ?? "Unsaved transcript")
        .lineLimit(1).truncationMode(.middle).font(.mono(12))
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 6) {
          ForEach(session.transcript.segments) { segment in
            Text(segment.text).textSelection(.enabled)
          }
          Text(session.transcript.draft).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.frame(height: 104)
      HStack {
        Button(copied ? "COPIED" : "COPY") {
          NSPasteboard.general.clearContents()
          copied = NSPasteboard.general.setString(session.transcript.text, forType: .string)
        }.task(id: copied) {
          if copied {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
          }
        }
        Spacer()
        Menu("EXPORT") {
          ForEach(Transcript.Format.allCases, id: \.self) { format in
            Button(format.rawValue.uppercased() + "…") { session.save(format) }
              .disabled(format != .txt && session.transcript.segments.isEmpty)
          }
        }.menuStyle(.borderlessButton).fixedSize()
        Spacer()
        Button("CLEAR") { confirmClear = true }.confirmationDialog(
          "Clear this transcript?", isPresented: $confirmClear
        ) {
          Button("Clear from LiveCaption", role: .destructive) { session.clearTranscript() }
        } message: {
          Text("Files you saved will stay on disk.")
        }
      }.buttonStyle(Press()).font(.mono(13))
    }.padding(.top, 10)
  }
}

func clockText(_ seconds: Int) -> String {
  String(format: "%02d:%02d", seconds / 60, seconds % 60)
}
