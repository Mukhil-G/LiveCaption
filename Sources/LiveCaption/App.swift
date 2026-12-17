import CaptionCore
import SwiftUI

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  private let session = Session()
  private var window: NSWindow!
  private var panel: NSPanel?
  private var item: NSStatusItem!

  static func main() {
    let application = NSApplication.shared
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
          window.setContentSize(size)
        })
    view.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
    window = NSWindow(
      contentRect: NSRect(origin: .zero, size: view.fittingSize),
      styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.title = "LiveCaption"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .darkAqua)
    window.isReleasedWhenClosed = false
    window.isMovableByWindowBackground = true
    window.contentView = view
    window.setContentSize(view.fittingSize)
    window.center()
    window.delegate = self
    session.showOverlay = { [weak self] in self?.showOverlay() }
    session.hideOverlay = { [weak self] in
      self?.panel?.orderOut(nil)
      self?.panel = nil
      self?.item.button?.contentTintColor = nil
    }
    session.showWindow = { [weak self] in self?.show() }

    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image = NSImage(
      systemSymbolName: "captions.bubble", accessibilityDescription: "LiveCaption")
    item.menu = NSMenu()
    item.menu?.delegate = self
    let main = NSMenu()
    let appMenu = NSMenu()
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
      if let i = CommandLine.arguments.firstIndex(of: "--check-words"),
        CommandLine.arguments.indices.contains(i + 1)
      {
        Task {
          session.replay = URL(fileURLWithPath: CommandLine.arguments[i + 1])
          try? await Task.sleep(for: .seconds(1))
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
          session.start(demo: true)
          try? await Task.sleep(for: .seconds(7))
          if let panel { snapshot(panel, "overlay") }
          for _ in 1...25 where session.active { try? await Task.sleep(for: .seconds(1)) }
          try? await Task.sleep(for: .seconds(1))
          snapshot(window, "transcript")
          session.printTiming()
          print(session.transcript.text, session.message ?? "")
          exit(session.transcript.text.isEmpty ? 1 : 0)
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

  @objc private func clickThrough() { panel?.ignoresMouseEvents.toggle() }

  @objc private func toggle() {
    if session.active { session.stop() } else { session.start() }
  }

  @objc private func show() {
    NSApp.activate(ignoringOtherApps: true)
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
    let frame = NSRect(x: screen.midX - width / 2, y: screen.minY + 54, width: width, height: 280)
    let panel = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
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
    item.button?.contentTintColor = .systemMint
    window.orderOut(nil)
    panel.orderFrontRegardless()
  }
}
