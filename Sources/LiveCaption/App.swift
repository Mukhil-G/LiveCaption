import CaptionCore
import SwiftUI

private final class DashboardWindow: NSWindow {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }
}

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  private let session = Session()
  private var window: NSWindow!
  private var panel: NSPanel?
  private var item: NSStatusItem!

  static func main() {
    let application = NSApplication.shared
    // Also cover launches from another copy of the signed bundle.
    if let id = Bundle.main.bundleIdentifier,
      let running = NSRunningApplication.runningApplications(withBundleIdentifier: id)
        .first(where: { $0 != .current && !$0.isTerminated }),
      let url = running.bundleURL
    {
      NSWorkspace.shared.open(url)
      return
    }
    let delegate = App()
    application.delegate = delegate
    application.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { application.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let view = NSHostingView(
      rootView: Dashboard(session: session)
        .fixedSize()
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { [weak self] size in
          guard let window = self?.window else { return }
          let top = window.frame.maxY
          var frame = NSRect(
            x: window.frame.minX, y: top - size.height, width: size.width, height: size.height)
          if let screen = window.screen {
            frame.origin.y = max(frame.minY, screen.visibleFrame.minY)
          }
          window.setFrame(frame, display: true)
        })
    view.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
    window = DashboardWindow(
      contentRect: NSRect(origin: .zero, size: view.fittingSize),
      styleMask: [.borderless, .miniaturizable],
      backing: .buffered, defer: false)
    window.title = "LiveCaption"
    window.appearance = NSAppearance(named: .aqua)
    window.backgroundColor = NSColor(white: 0.925, alpha: 1)
    window.hasShadow = true
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    window.isMovableByWindowBackground = false
    window.contentView = view
    window.setContentSize(view.fittingSize)
    window.center()
    window.delegate = self
    session.dismissWindow = { [weak self] in self?.window.orderOut(nil) }
    session.minimizeWindow = { [weak self] in self?.window.miniaturize(nil) }
    session.showOverlay = { [weak self] in self?.showOverlay() }
    session.hideOverlay = { [weak self] in
      self?.panel?.orderOut(nil)
      self?.panel = nil
      self?.item.button?.image = NSImage(
        systemSymbolName: "captions.bubble", accessibilityDescription: "LiveCaption")
    }
    session.showAbout = { [weak self] in self?.about() }
    session.showWindow = { [weak self] in self?.show() }

    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image = NSImage(
      systemSymbolName: "captions.bubble", accessibilityDescription: "LiveCaption")
    item.menu = NSMenu()
    item.menu?.delegate = self
    let main = NSMenu()
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "About LiveCaption", action: #selector(about), keyEquivalent: "")
      .target = self
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Close Window", action: #selector(closeWindow), keyEquivalent: "w")
      .target = self
    appMenu.addItem(withTitle: "Minimize", action: #selector(minimize), keyEquivalent: "m").target =
      self
    appMenu.addItem(
      withTitle: "Quit LiveCaption", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let first = NSMenuItem()
    first.submenu = appMenu
    main.addItem(first)
    let edit = NSMenu(title: "Edit")
    for (label, action, key) in [
      ("Copy", "copy:", "c"), ("Select All", "selectAll:", "a"),
      ("Paste", "paste:", "v"), ("Cut", "cut:", "x"),
    ] {
      edit.addItem(withTitle: label, action: Selector(action), keyEquivalent: key)
    }
    let second = NSMenuItem()
    second.submenu = edit
    main.addItem(second)
    NSApp.mainMenu = main
    show()
    if CommandLine.arguments.contains("--check-system-audio") {
      Task { await checkSystemAudio() }
    }
    #if DEBUG
      if CommandLine.arguments.contains("--check-layout") {
        Task {
          try? await Task.sleep(for: .milliseconds(500))
          snapshot(window, "welcome")
          session.adjusting = true
          session.demo = true
          session.caption = "Drag captions anywhere."
          showOverlay()
          guard let panel else { exit(1) }
          let font = NSFont.monospacedSystemFont(ofSize: session.size, weight: .medium)
          let text = (session.caption as NSString).size(withAttributes: [.font: font])
          panel.setContentSize(NSSize(width: ceil(text.width) + 96, height: ceil(text.height) + 84))
          try? await Task.sleep(for: .milliseconds(300))
          let initialStyle = session.textOnly
          let initialOpacity = session.opacity
          panel.ignoresMouseEvents = true
          session.textOnly = false
          try? await Task.sleep(for: .milliseconds(200))
          snapshot(window, "settings")
          snapshot(panel, "caption")
          session.textOnly = true
          try? await Task.sleep(for: .milliseconds(200))
          snapshot(window, "settings-text-only")
          snapshot(panel, "text-only")
          let persisted = Session().textOnly
          session.textOnly = initialStyle
          guard persisted, session.opacity == initialOpacity else { exit(1) }
          for size in [16.0, 28.0, 52.0] {
            let font = NSFont.monospacedSystemFont(ofSize: size, weight: .medium)
            for width in [320.0, 836.0] {
              let sample = String(repeating: "Welcome 👋 こんにちは café ", count: 25) + "end"
              let lines = Overlay.tail(sample, font: font, width: width)
              guard lines.hasSuffix("end"), lines.split(separator: "\n").count == 3 else { exit(1) }
            }
          }
          print("Overlay layout check passed")
          exit(0)
        }
      } else if CommandLine.arguments.contains("--check-private") {
        Task {
          try? await Task.sleep(for: .seconds(1))
          snapshot(window, "welcome")
          guard !session.saveTranscript else { exit(1) }
          session.start(demo: true)
          for _ in 0..<100 where session.active && session.caption.isEmpty {
            try? await Task.sleep(for: .milliseconds(100))
          }
          let appeared = !session.caption.isEmpty
          session.stop()
          for _ in 0..<100 where session.active { try? await Task.sleep(for: .milliseconds(100)) }
          let passed =
            appeared && session.message == nil && !session.active
            && session.transcript.text.isEmpty && session.caption.isEmpty
            && session.displayDraft.isEmpty && !session.hasTranscript && !session.saveTranscript
          if let message = session.message { print(message) }
          print(passed ? "Live-only check passed" : "Live-only check failed")
          exit(passed ? 0 : 1)
        }
      } else if let i = CommandLine.arguments.firstIndex(of: "--check-words"),
        CommandLine.arguments.indices.contains(i + 1)
      {
        Task {
          session.replay = URL(fileURLWithPath: CommandLine.arguments[i + 1])
          try? await Task.sleep(for: .seconds(1))
          session.saveTranscript = true
          session.start(demo: true)
          while session.active { try? await Task.sleep(for: .milliseconds(100)) }
          if let message = session.message {
            print(message)
            exit(1)
          }
          print("FINAL", session.transcript.text.replacingOccurrences(of: "\n", with: " "))
          exit(0)
        }
      } else if CommandLine.arguments.contains("--check-demo") {
        Task {
          try? await Task.sleep(for: .seconds(1))
          snapshot(window, "welcome")
          session.saveTranscript = true
          try? await Task.sleep(for: .milliseconds(200))
          snapshot(window, "opt-in")
          session.start(demo: true)
          try? await Task.sleep(for: .seconds(7))
          if let panel { snapshot(panel, "overlay") }
          snapshot(window, "playing")
          for _ in 1...25 where session.active { try? await Task.sleep(for: .seconds(1)) }
          try? await Task.sleep(for: .seconds(1))
          snapshot(window, "transcript")
          session.printTiming()
          print(session.transcript.text, session.message ?? "")
          exit(session.hasTranscript && !session.saveTranscript && session.message == nil ? 0 : 1)
        }
      }
    #endif
  }

  #if DEBUG
    private func snapshot(_ target: NSWindow, _ name: String) {
      guard let view = target.contentView,
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
      else { return }
      view.cacheDisplay(in: view.bounds, to: rep)
      try? rep.representation(using: .png, properties: [:])?.write(
        to: URL(fileURLWithPath: ".build/\(name).png"))
    }
  #endif

  // Explicit, bounded opt-in smoke test. Never print captured speech.
  private func checkSystemAudio() async {
    // Render speech before capture so synthesis latency is not counted as
    // recognition latency. Playback is a separate process, like a media player.
    let fixture = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).aiff")
    let synthesis = Process()
    synthesis.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    synthesis.arguments = [
      "-o", fixture.path,
      "Welcome to live captions. Today we are testing speech recognition on your Mac.",
    ]
    do {
      try synthesis.run()
      while synthesis.isRunning { try await Task.sleep(for: .milliseconds(25)) }
      guard synthesis.terminationStatus == 0 else { throw CaptionError("Speech synthesis failed") }
    } catch {
      try? FileManager.default.removeItem(at: fixture)
      print("Could not generate the test phrase.")
      exit(1)
    }
    session.saveTranscript = true
    session.start()
    for _ in 0..<200 where session.phase == .preparing {
      try? await Task.sleep(for: .milliseconds(100))
    }
    if session.phase == .live {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
      process.arguments = ["-v", "0.2", fixture.path]
      session.markPlayback()
      try? process.run()
      for _ in 0..<90 where session.phase == .live {
        try? await Task.sleep(for: .milliseconds(100))
      }
    }
    if session.active { session.stop() }
    for _ in 0..<150 where session.active {
      try? await Task.sleep(for: .milliseconds(100))
    }
    try? FileManager.default.removeItem(at: fixture)
    session.printTiming()
    let text = session.transcript.text
    let passed =
      text.localizedCaseInsensitiveContains("captions")
      && text.localizedCaseInsensitiveContains("testing")
    print(session.message ?? (passed ? "System audio test passed" : "Test sentence not detected"))
    exit(passed ? 0 : 1)
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    let toggle = menu.addItem(
      withTitle: session.active ? "Stop Captions" : "Start Captions",
      action: #selector(toggle), keyEquivalent: "")
    toggle.target = self
    menu.addItem(withTitle: "Show LiveCaption", action: #selector(show), keyEquivalent: "").target =
      self
    if let panel {
      let pass = menu.addItem(
        withTitle: "Click Through Captions", action: #selector(clickThrough), keyEquivalent: "")
      pass.target = self
      pass.state = panel.ignoresMouseEvents ? .on : .off
    }
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Quit LiveCaption", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
  }

  @objc private func about() {
    NSApp.orderFrontStandardAboutPanel(options: [
      .credits: NSAttributedString(string: "MIT License  ·  github.com/Mukhil-G/LiveCaption")
    ])
  }

  @objc private func closeWindow() { session.dismissWindow() }
  @objc private func minimize() { session.minimizeWindow() }

  @objc private func clickThrough() { panel?.ignoresMouseEvents.toggle() }

  @objc private func toggle() {
    if session.active { session.stop() } else { session.start() }
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if (session.active && session.saveTranscript)
      || (session.hasTranscript && session.savedName == nil)
    {
      let alert = NSAlert()
      alert.messageText = "Quit without saving your transcript?"
      alert.informativeText = "Any unsaved text will be lost."
      alert.addButton(withTitle: "Keep LiveCaption open")
      alert.addButton(withTitle: "Quit without saving")
      guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
    }
    guard session.active else { return .terminateNow }
    Task {
      await session.shutdown()
      sender.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }

  @objc private func show() {
    NSApp.activate(ignoringOtherApps: true)
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }

  private func showOverlay() {
    let screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
    let width = min(900, screen.width - 32)
    let frame = NSRect(x: screen.midX - width / 2, y: screen.minY + 54, width: width, height: 320)
    let panel = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.isRestorable = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.isMovableByWindowBackground = true
    panel.hidesOnDeactivate = false
    panel.level = .floating
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    let view = NSHostingView(rootView: Overlay(session: session))
    view.sizingOptions = []
    panel.contentView = view
    self.panel = panel
    item.button?.image = NSImage(
      systemSymbolName: "captions.bubble.fill", accessibilityDescription: "Stop captions")
    if !session.demo { window.orderOut(nil) }
    panel.orderFrontRegardless()
  }
}
