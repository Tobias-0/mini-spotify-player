import Cocoa
import Carbon.HIToolbox

// MARK: - Spotify bridge (AppleScript, no login/API key needed)

struct TrackInfo: Equatable {
    var playing = false
    var title = ""
    var artist = ""
    var artworkURL = ""
}

enum Spotify {
    static let bundleID = "com.spotify.client"

    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    @discardableResult
    static func run(_ source: String) -> String? {
        var err: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
        return result?.stringValue
    }

    static func fetch() -> TrackInfo? {
        guard isRunning else { return nil }
        let script = """
        tell application "Spotify"
            if player state is stopped then return "stopped"
            set t to current track
            return (player state as string) & "\u{1F}" & (name of t) & "\u{1F}" & (artist of t) & "\u{1F}" & (artwork url of t)
        end tell
        """
        guard let out = run(script), out != "stopped" else { return nil }
        let p = out.components(separatedBy: "\u{1F}")
        guard p.count >= 4 else { return nil }
        return TrackInfo(playing: p[0] == "playing", title: p[1], artist: p[2], artworkURL: p[3])
    }

    static func command(_ cmd: String) {
        guard isRunning else {
            launch()
            return
        }
        run("tell application \"Spotify\" to \(cmd)")
    }

    /// Opens Spotify wherever it's installed (not just /Applications).
    static func launch() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}

// MARK: - Global hotkeys (Carbon; no Accessibility permission needed)

enum HotKeys {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var refs: [EventHotKeyRef?] = []
    private static var installed = false

    /// Registers a system-wide shortcut. keyCode is a kVK_* virtual key code.
    static func register(keyCode: Int, modifiers: Int, _ action: @escaping () -> Void) {
        if !installed { installHandler() }
        let id = UInt32(actions.count + 1)
        actions[id] = action
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x4D535054) /* 'MSPT' */, id: id)
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hkID,
                            GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }

    /// Hands the shortcuts back to other apps.
    static func unregisterAll() {
        for case let ref? in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
        actions.removeAll()
    }

    private static func installHandler() {
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hkID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            if let action = HotKeys.actions[hkID.id] {
                DispatchQueue.main.async { action() }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}

// MARK: - UI helpers

final class DragView: NSVisualEffectView {
    private var dragStart: NSPoint?      // mouse location (screen coords) at mouse-down
    private var originAtStart: NSPoint?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }   // app is never active

    /// Everything except the buttons (art, labels, gaps) counts as the background.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        var view: NSView? = hit
        while let v = view, v !== self {
            if v is NSButton { return hit }
            view = v.superview
        }
        return self
    }

    override func rightMouseDown(with event: NSEvent) { showMenu(event) }

    private func showMenu(_ event: NSEvent) {
        guard let menu else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {   // Control-click = right-click
            showMenu(event)
            return
        }
        if event.clickCount == 2 {          // double-click → bring up Spotify
            Spotify.launch()
            return
        }
        dragStart = NSEvent.mouseLocation
        originAtStart = window?.frame.origin
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let start = dragStart, let origin = originAtStart else { return }
        let now = NSEvent.mouseLocation
        window.setFrameOrigin(NSPoint(x: origin.x + now.x - start.x, y: origin.y + now.y - start.y))
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil; originAtStart = nil }
        guard let window, dragStart != nil else { return }
        CornerSnap.snap(window, animated: true)
    }
}

enum CornerSnap {
    static let margin: CGFloat = 16

    /// Moves the window to the nearest corner of whichever screen holds its center.
    static func snap(_ window: NSWindow, animated: Bool) {
        let f = window.frame
        let center = NSPoint(x: f.midX, y: f.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) }
            ?? window.screen ?? NSScreen.main
        guard let vis = screen?.visibleFrame else { return }

        let left = vis.minX + margin, right = vis.maxX - f.width - margin
        let bottom = vis.minY + margin, top = vis.maxY - f.height - margin
        let x = center.x < vis.midX ? left : right
        let y = center.y < vis.midY ? bottom : top
        let target = NSRect(x: x, y: y, width: f.width, height: f.height)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().setFrame(target, display: true)
            }
        } else {
            window.setFrame(target, display: true)
        }
    }
}

final class IconButton: NSButton {
    init(symbol: String, size: CGFloat, action: Selector, target: AnyObject) {
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageOnly
        contentTintColor = .labelColor
        self.target = target
        self.action = action
        setSymbol(symbol, size: size)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 26).isActive = true
        heightAnchor.constraint(equalToConstant: 26).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func setSymbol(_ name: String, size: CGFloat) {
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        image = NSImage(systemSymbolName: name, accessibilityDescription: name)?.withSymbolConfiguration(cfg)
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: NSPanel!
    let art = NSImageView()
    let titleLabel = NSTextField(labelWithString: "Spotify")
    let artistLabel = NSTextField(labelWithString: "Not playing")
    var playButton: IconButton!
    var lastArtURL = ""
    var current: TrackInfo?

    func applicationDidFinishLaunching(_ note: Notification) {
        buildPanel()
        refresh()

        // Instant updates when Spotify changes track / state
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(spotifyChanged),
            name: NSNotification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
        // Fallback poll (also catches Spotify quitting/launching)
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }

        // Show / hide along with Spotify. The app itself stays running so it can notice a launch.
        for name in [NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(appsChanged(_:)), name: name, object: nil)
        }
        setWidgetShown(Spotify.isRunning)
    }

    @objc func appsChanged(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard app?.bundleIdentifier == Spotify.bundleID else { return }
        setWidgetShown(note.name == NSWorkspace.didLaunchApplicationNotification)
    }

    func setWidgetShown(_ shown: Bool) {
        HotKeys.unregisterAll()
        guard shown else {
            panel.orderOut(nil)
            return
        }
        // ⌘. = next song, ⌘, = previous song (system-wide while the widget is shown)
        HotKeys.register(keyCode: kVK_ANSI_Period, modifiers: cmdKey) { [weak self] in self?.next() }
        HotKeys.register(keyCode: kVK_ANSI_Comma, modifiers: cmdKey) { [weak self] in self?.prev() }
        panel.orderFrontRegardless()
        refresh()
    }

    func buildPanel() {
        let w: CGFloat = 300, h: CGFloat = 60
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isMovableByWindowBackground = false   // DragView handles dragging + snapping
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.alphaValue = 0.92

        let bg = DragView(frame: panel.contentView!.bounds)
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.maskImage = Self.roundedMask(radius: 14)   // clips blur + shadow to true rounded shape
        bg.autoresizingMask = [.width, .height]
        panel.contentView = bg
        panel.invalidateShadow()

        art.wantsLayer = true
        art.layer?.cornerRadius = 6
        art.layer?.masksToBounds = true
        art.imageScaling = .scaleProportionallyUpOrDown
        art.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)
        art.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        artistLabel.font = .systemFont(ofSize: 11)
        artistLabel.textColor = .secondaryLabelColor
        for l in [titleLabel, artistLabel] {
            l.lineBreakMode = .byTruncatingTail
            l.cell?.truncatesLastVisibleLine = true
            l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        let text = NSStackView(views: [titleLabel, artistLabel])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1

        let prev = IconButton(symbol: "backward.fill", size: 12, action: #selector(prev), target: self)
        playButton = IconButton(symbol: "play.fill", size: 15, action: #selector(playPause), target: self)
        let next = IconButton(symbol: "forward.fill", size: 12, action: #selector(next), target: self)
        let controls = NSStackView(views: [prev, playButton, next])
        controls.spacing = 2
        controls.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView()
        row.setViews([art, text], in: .leading)
        row.setViews([controls], in: .trailing)   // pin buttons to the right edge
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        bg.addSubview(row)

        NSLayoutConstraint.activate([
            art.widthAnchor.constraint(equalToConstant: 42),
            art.heightAnchor.constraint(equalToConstant: 42),
            row.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 9),
            row.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: bg.centerYAnchor),
        ])

        // Right-click menu
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Spotify", action: #selector(openSpotify), keyEquivalent: "")
        let pin = NSMenuItem(title: "Always on Top", action: #selector(toggleOnTop(_:)), keyEquivalent: "")
        pin.state = .on
        menu.addItem(pin)
        menu.addItem(.separator())
        for label in ["Next Song   ⌘.", "Previous Song   ⌘,"] {
            let item = NSMenuItem(title: label, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mini Spotify Player", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != nil {
            item.target = item.action == #selector(NSApp.terminate(_:)) ? NSApp : self
        }
        bg.menu = menu

        // Default spot: bottom-right corner; afterwards remembers where you drag it
        if !panel.setFrameUsingName("MiniSpotPanel"), let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - w - 16, y: screen.minY + 16))
        }
        panel.setFrameAutosaveName("MiniSpotPanel")
        CornerSnap.snap(panel, animated: false)

        // Re-snap if displays are plugged/unplugged or the Dock/resolution changes
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let panel = self?.panel else { return }
            CornerSnap.snap(panel, animated: true)
        }
    }

    /// Resizable rounded-rect mask; the window server uses it for both the blur and the shadow.
    static func roundedMask(radius r: CGFloat) -> NSImage {
        let size = NSSize(width: r * 2 + 1, height: r * 2 + 1)
        let img = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        return img
    }

    // MARK: actions
    @objc func prev() { Spotify.command("previous track"); refreshSoon() }
    @objc func next() { Spotify.command("next track"); refreshSoon() }
    @objc func playPause() {
        // Optimistic toggle so the icon feels instant
        if var c = current { c.playing.toggle(); apply(c) }
        Spotify.command("playpause"); refreshSoon()
    }
    @objc func openSpotify() { Spotify.launch() }
    @objc func toggleOnTop(_ item: NSMenuItem) {
        item.state = item.state == .on ? .off : .on
        panel.level = item.state == .on ? .floating : .normal
    }
    @objc func spotifyChanged() { refresh() }

    func refreshSoon() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.refresh() } }

    func refresh() {
        let info = Spotify.fetch()
        if info != current { apply(info) }
    }

    func apply(_ info: TrackInfo?) {
        current = info
        guard let info else {
            titleLabel.stringValue = "Spotify"
            artistLabel.stringValue = Spotify.isRunning ? "Not playing" : "Click ▶ to open"
            playButton.setSymbol("play.fill", size: 15)
            art.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)
            lastArtURL = ""
            return
        }
        titleLabel.stringValue = info.title
        artistLabel.stringValue = info.artist
        playButton.setSymbol(info.playing ? "pause.fill" : "play.fill", size: 15)
        panel.contentView?.toolTip = "\(info.title) — \(info.artist)"
        loadArt(info.artworkURL)
    }

    func loadArt(_ urlString: String) {
        guard urlString != lastArtURL, let url = URL(string: urlString) else { return }
        lastArtURL = urlString
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data, let img = NSImage(data: data) else { return }
            DispatchQueue.main.async {
                if self.lastArtURL == urlString { self.art.image = img }
            }
        }.resume()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // no Dock icon
app.run()
