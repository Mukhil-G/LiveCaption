import CaptionCore
import SwiftUI

struct Dashboard: View {
  @Bindable var session: Session
  @State private var expanded = false
  @State private var copied = false
  @State private var confirmClear = false

  var body: some View {
    VStack(spacing: 8) {
      Ticket {
        VStack(alignment: .leading, spacing: 0) {
          header
          detail.frame(width: 344, height: 128)
          controls
        }.padding(.horizontal, 16).padding(.bottom, 12)
          .frame(width: 376, height: 376)
      }
      HStack(spacing: 4) {
        if !session.active {
          if session.connected {
            FooterLink("Try sample") { session.start(demo: true) }
              .help("Transcribe a silent sample without capturing system audio")
          } else {
            FooterLink("Reconnect") { Task { await session.refresh() } }
          }
        } else {
          Text(clockText(session.elapsed)).font(.mono(13)).frame(width: 96, height: 40)
        }
        FooterLink(expanded ? "Done" : "Settings") { expanded.toggle() }
          .keyboardShortcut(",", modifiers: .command)
          .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        FooterLink("About") { session.showAbout() }
      }
    }
    .onChange(of: session.message) { _, message in
      if message != nil { expanded = false }
    }
    .onChange(of: session.hasTranscript) { _, available in
      if available { expanded = false }
    }
    .padding(.horizontal, 36).padding(.top, 35).padding(.bottom, 14)
    .font(.mono()).foregroundStyle(Color.ink)
    .background(Color.paper.gesture(WindowDragGesture())).preferredColorScheme(.light)
    .task {
      while !Task.isCancelled {
        await session.refresh()
        try? await Task.sleep(for: .seconds(5))
      }
    }
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top, spacing: 0) {
        Signal()
        Spacer()
        Button {
          session.minimizeWindow()
        } label: {
          Image(systemName: "minus").frame(width: 28, height: 28).contentShape(Rectangle())
        }.accessibilityLabel("Minimize").help("Minimize")
        Button {
          session.dismissWindow()
        } label: {
          Image(systemName: "xmark").frame(width: 28, height: 28).contentShape(Rectangle())
        }.accessibilityLabel("Close window").help(
          "Close window and keep LiveCaption in the menu bar")
      }.font(.system(size: 12)).foregroundStyle(Color.muted)
        .buttonStyle(Press()).padding(.trailing, -6)
      Spacer()
      Text("LiveCaption").font(.mono(19, .medium)).padding(.bottom, 4)
      HStack(spacing: 7) {
        Text(session.active ? session.status : session.connected ? "Hex ready" : "Hex offline")
        Circle().fill(session.connected ? Color(red: 0.49, green: 0.94, blue: 0.29) : Color.orange)
          .frame(width: 6, height: 6)
        Spacer()
        Text(
          session.active
            ? (session.engine.contains("· Fast") ? "Fast" : "Standard") : "System audio"
        )
        .help(session.active ? session.engine : "Capture playback from all apps")
      }.font(.mono(13)).foregroundStyle(Color.muted)
    }
    .padding(.top, 16).padding(.bottom, 14).frame(height: 137)
    .contentShape(Rectangle()).gesture(WindowDragGesture()).padding(.bottom, 19)
  }

  private var controls: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack {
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
        Spacer()
        HStack(spacing: 3) {
          Image(systemName: "command")
          Image(systemName: "return")
        }.font(.system(size: 13)).foregroundStyle(Color.muted).accessibilityHidden(true)
      }
      Setting(title: "Save transcript", enabled: $session.saveTranscript)
        .keyboardShortcut("s", modifiers: [.command, .shift])
        .disabled(session.active)
        .help("Off clears captions on stop. On asks where to save a text file after this session.")
    }
  }

  // Reserve the same space in every state so toggles never displace the primary action.
  @ViewBuilder private var detail: some View {
    if expanded {
      settings
    } else if session.hasTranscript {
      transcript
    } else if let message = session.message {
      ScrollView {
        Text(message).font(.mono(12)).foregroundStyle(Color(red: 0.62, green: 0.12, blue: 0.08))
          .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
      }.padding(.vertical, 10)
    } else if session.saveTranscript {
      Text(
        session.demo && session.active
          ? "Sample only. No file will be saved." : "Choose a file on stop. This session only."
      )
      .font(.mono(12)).foregroundStyle(Color.muted)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      .padding(.bottom, 10)
    } else {
      Color.clear
    }
  }

  private var settings: some View {
    VStack(spacing: 1) {
      Scale(title: "Text size", value: $session.size, range: 16...52, step: 2, suffix: " pt")
      Scale(title: "Background", value: $session.opacity, range: 0.2...1, step: 0.02, suffix: "%")
      Setting(title: "Fast previews", enabled: $session.fastEnabled).disabled(session.active)
        .help("Parakeet Unified English only. Uses more energy and memory.")
      rule
    }
  }

  private var rule: some View { Rectangle().fill(Color.rule).frame(height: 1) }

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
    VStack(alignment: .leading, spacing: 4) {
      let status =
        session.message ?? session.savedName.map { "Saved · " + $0 } ?? "Unsaved transcript"
      Text(status).lineLimit(1).truncationMode(.middle).font(.mono(12)).foregroundStyle(Color.muted)
        .help(status)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 6) {
          ForEach(session.transcript.segments) { segment in
            Text(segment.text).textSelection(.enabled)
          }
          Text(session.transcript.draft).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.frame(height: 68)
      HStack {
        Button(copied ? "Copied" : "Copy") {
          NSPasteboard.general.clearContents()
          copied = NSPasteboard.general.setString(session.transcript.text, forType: .string)
        }.task(id: copied) {
          if copied {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
          }
        }
        Spacer()
        Menu("Export") {
          ForEach(Transcript.Format.allCases, id: \.self) { format in
            Button(format.rawValue.uppercased() + "…") { session.save(format) }
              .disabled(format != .txt && session.transcript.segments.isEmpty)
          }
        }.menuStyle(.borderlessButton).fixedSize()
        Spacer()
        Button("Clear") { confirmClear = true }.confirmationDialog(
          "Clear this transcript?", isPresented: $confirmClear
        ) {
          Button("Clear from LiveCaption", role: .destructive) { session.clearTranscript() }
        } message: {
          Text("Files you saved will stay on disk.")
        }
      }.buttonStyle(Press()).font(.mono(13))
      rule
    }.padding(.vertical, 3)
  }
}

func clockText(_ seconds: Int) -> String {
  String(format: "%02d:%02d", seconds / 60, seconds % 60)
}
