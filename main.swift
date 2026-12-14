import AppKit
import ServiceManagement

// Foldereel: watches QuickTime Player and opens the next video in the folder when one ends.

let quickTimeID = "com.apple.QuickTimePlayerX"

struct Movie {
    let path: String
    let time, duration: Double
    let playing, looping, presenting, muted: Bool
    let volume, rate: Double
}

func quoted(_ s: String) -> String {
    "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
}

/// Small pill shown on the video window while the mouse is over it.
final class OverlayButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class Overlay {
    let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 210, height: 26),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let previous = OverlayButton(frame: NSRect(x: 4, y: 0, width: 30, height: 26))
    let button = OverlayButton(frame: NSRect(x: 34, y: 0, width: 112, height: 26))
    let next = OverlayButton(frame: NSRect(x: 146, y: 0, width: 30, height: 26))
    let list = OverlayButton(frame: NSRect(x: 176, y: 0, width: 30, height: 26))
    var videos: [Int: Movie] = [:]            // QuickTime window number -> video
    private(set) var hovered: Movie?          // video the buttons act on
    private(set) var moving = false           // the video window is being dragged or animated
    private var lastWindow: (id: Int, frame: NSRect)?
    private var lastMouse = NSPoint.zero
    private var lastMove = Date.distantPast

    init(target: AnyObject, toggle: Selector, previous previousAction: Selector, next nextAction: Selector, list listAction: Selector) {
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let pill = NSView(frame: NSRect(x: 0, y: 0, width: 210, height: 26))
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 13
        pill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.65).cgColor
        for (b, action) in [(previous, previousAction), (button, toggle), (next, nextAction), (list, listAction)] {
            b.isBordered = false
            b.title = ""
            b.contentTintColor = .white
            b.target = target
            b.action = action
            pill.addSubview(b)
        }
        button.imagePosition = .imageLeading
        button.imageHugsTitle = true
        previous.imagePosition = .imageOnly
        next.imagePosition = .imageOnly
        list.imagePosition = .imageOnly
        list.image = NSImage(systemSymbolName: "list.bullet", accessibilityDescription: "Up Next and Playback Options")
        previous.image = NSImage(systemSymbolName: "backward.fill", accessibilityDescription: "Previous Video")
        next.image = NSImage(systemSymbolName: "forward.fill", accessibilityDescription: "Next Video")
        panel.contentView = pill
    }

    func show(enabled: Bool) {
        let color = NSColor.white.withAlphaComponent(enabled ? 1 : 0.6)
        button.image = NSImage(systemSymbolName: enabled ? "checkmark.circle.fill" : "circle", accessibilityDescription: nil)
        button.contentTintColor = color
        button.attributedTitle = NSAttributedString(string: enabled ? " Autoplay On" : " Autoplay Off", attributes: [
            .foregroundColor: color, .font: NSFont.systemFont(ofSize: 11, weight: .medium)])
    }

    var mouseDown: Bool { NSEvent.pressedMouseButtons & 1 != 0 }

    func update() {
        // Another app's window can't be followed without lag, so stay hidden until it is let go.
        if moving && mouseDown { return }
        let mouse = NSEvent.mouseLocation
        if mouse != lastMouse { lastMouse = mouse; lastMove = Date() }
        let overButton = panel.isVisible && panel.frame.contains(mouse)
        // Like QuickTime's own controls, disappear when the mouse rests.
        guard overButton || Date().timeIntervalSince(lastMove) < 2.5,
              let (id, frame) = videoWindow(under: mouse) else { panel.orderOut(nil); lastWindow = nil; moving = false; return }
        let moved = lastWindow.map { $0.id == id && $0.frame != frame } ?? false
        lastWindow = (id, frame)
        moving = moved
        if moved { panel.orderOut(nil); return }   // shown again once two checks agree
        hovered = videos[id]
        panel.setFrameOrigin(NSPoint(x: frame.maxX - panel.frame.width - 10, y: frame.maxY - panel.frame.height - 36))
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Number and frame of the video window under the mouse, if no other window covers it there.
    private func videoWindow(under mouse: NSPoint) -> (Int, NSRect)? {
        guard !videos.isEmpty, let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: quickTimeID).map { Int($0.processIdentifier) })
        for w in list {
            guard let dict = w[kCGWindowBounds as String] as? NSDictionary, var f = CGRect(dictionaryRepresentation: dict),
                  let pid = w[kCGWindowOwnerPID as String] as? Int, let id = w[kCGWindowNumber as String] as? Int else { continue }
            f.origin.y = primary.frame.maxY - f.maxY   // top-left to bottom-left coordinates
            guard f.contains(mouse) else { continue }
            if pids.contains(pid) {
                if videos[id] != nil { return (id, f) }
                continue                               // QuickTime's floating controls
            }
            if w[kCGWindowLayer as String] as? Int == 0 { return nil }
        }
        return nil
    }
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    var status: String?   // last problem, shown in the menu
    let playlist = Playlist(shuffle: UserDefaults.standard.bool(forKey: "shuffle"),
                            loop: UserDefaults.standard.bool(forKey: "loop"))
    var repeatVideo: Bool {
        get { UserDefaults.standard.bool(forKey: "repeatVideo") }
        set { UserDefaults.standard.set(newValue, forKey: "repeatVideo") }
    }
    var lastPlaying: [String: Movie] = [:]   // movies that were playing at the previous check
    var advancing = false
    lazy var overlay = Overlay(target: self, toggle: #selector(toggleAutoplay),
                               previous: #selector(overlayPrevious), next: #selector(overlayNext), list: #selector(overlayList))
    var frontMovie: Movie?
    // While a video changes: the app the user is working in, which must keep the focus.
    var workingApp: NSRunningApplication?
    var keepFocusUntil = Date.distantPast
    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "enabled") }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        setStatus(nil)
        // Open at login by default; after the first launch the menu item decides.
        if !UserDefaults.standard.bool(forKey: "loginConfigured") {
            do {
                try SMAppService.mainApp.register()
                UserDefaults.standard.set(true, forKey: "loginConfigured")
            } catch { NSLog("Cannot enable login item: %@", "\(error)") }
        }
        NSLog("Login item status: %ld (1 = enabled)", SMAppService.mainApp.status.rawValue)
        refresh()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        let hover = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.overlay.update() }
        RunLoop.main.add(hover, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        // React to the first drag event instead of waiting for the timer.
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] _ in
            self?.overlay.update()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add("Previous Video", #selector(menuPrevious), to: menu)
        add("Next Video", #selector(menuNext), to: menu)
        menu.addItem(.separator())
        add("Autoplay Next Video", #selector(toggleAutoplay), on: enabled, to: menu)
        addPlaybackOptions(to: menu)
        if let frontMovie { addUpNext(for: frontMovie, to: menu) }
        menu.addItem(.separator())
        add("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled, to: menu)
        if let status { menu.addItem(withTitle: status, action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Foldereel", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @discardableResult
    func add(_ title: String, _ action: Selector, on: Bool = false, to menu: NSMenu) -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        entry.target = self
        entry.state = on ? .on : .off
        return entry
    }

    func addPlaybackOptions(to menu: NSMenu) {
        for (title, symbol, action, on) in [
            ("Shuffle", "shuffle", #selector(toggleShuffle), playlist.shuffle),
            ("Loop Folder", "repeat", #selector(toggleLoop), playlist.loop),
            ("Repeat This Video", "repeat.1", #selector(toggleRepeat), repeatVideo),
        ] {
            add(title, action, on: on, to: menu).image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
    }

    struct Pick { let url: URL; let movie: Movie }

    func addUpNext(for movie: Movie, to menu: NSMenu) {
        menu.addItem(.separator())
        guard let upcoming = try? playlist.upNext(after: movie.path), let all = try? playlist.order(for: movie.path) else {
            menu.addItem(withTitle: "Can't read the video's folder", action: nil, keyEquivalent: "")
            return
        }
        func addVideo(_ url: URL, to menu: NSMenu) {
            let current = url.lastPathComponent == URL(fileURLWithPath: movie.path).lastPathComponent
            add(url.deletingPathExtension().lastPathComponent, #selector(playPicked), on: current, to: menu)
                .representedObject = Pick(url: url, movie: movie)
        }
        menu.addItem(.sectionHeader(title: repeatVideo ? "Up Next (after Repeat is turned off)" : "Up Next"))
        for url in upcoming.prefix(8) { addVideo(url, to: menu) }
        if upcoming.isEmpty { menu.addItem(withTitle: "Last video in this folder", action: nil, keyEquivalent: "") }
        let submenu = NSMenu()
        for url in all { addVideo(url, to: submenu) }
        menu.addItem(withTitle: "All Videos (\(all.count))", action: nil, keyEquivalent: "").submenu = submenu
    }

    func refresh() {
        overlay.show(enabled: enabled)
        item.button?.image = NSImage(systemSymbolName: enabled ? "forward.end.fill" : "forward.end",
                                     accessibilityDescription: "Foldereel")
    }

    func setStatus(_ text: String?) { status = text }

    @objc func toggleShuffle() {
        playlist.shuffle.toggle()
        UserDefaults.standard.set(playlist.shuffle, forKey: "shuffle")
    }

    @objc func toggleLoop() {
        playlist.loop.toggle()
        UserDefaults.standard.set(playlist.loop, forKey: "loop")
    }

    @objc func toggleRepeat() { repeatVideo.toggle() }

    @objc func playPicked(_ sender: NSMenuItem) {
        guard !advancing, let pick = sender.representedObject as? Pick else { return }
        play(pick.url, replacing: pick.movie, rate: pick.movie.rate, picked: true)
    }

    func videoMenu(for movie: Movie) -> NSMenu {
        let menu = NSMenu()
        addPlaybackOptions(to: menu)
        addUpNext(for: movie, to: menu)
        return menu
    }

    @objc func overlayList() {
        guard let movie = overlay.hovered else { return }
        videoMenu(for: movie).popUp(positioning: nil, at: NSPoint(x: 0, y: -6), in: overlay.list)
    }

    @objc func toggleAutoplay() { enabled.toggle(); lastPlaying = [:]; refresh() }

    /// Going full screen always activates QuickTime, even for a video opened in the background.
    /// Hand the focus back, unless the user switched to QuickTime themselves.
    @objc func appActivated(_ note: Notification) {
        guard let working = workingApp, Date() < keepFocusUntil,
              let activated = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        guard activated.bundleIdentifier == quickTimeID else { workingApp = activated; return }
        let sinceClick = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
        let commandDown = CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand)
        if sinceClick < 0.4 || commandDown { workingApp = nil; return }
        working.activate()
        // macOS may ignore that request from a background app; asking Launch Services works.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            guard self.workingApp == working, let url = working.bundleURL,
                  NSWorkspace.shared.frontmostApplication?.bundleIdentifier == quickTimeID else { return }
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    @objc func overlayPrevious() { navigate(.previous, from: overlay.hovered) }
    @objc func overlayNext() { navigate(.next, from: overlay.hovered) }
    @objc func menuPrevious() { navigate(.previous, from: frontMovie) }
    @objc func menuNext() { navigate(.next, from: frontMovie) }

    func navigate(_ direction: Direction, from movie: Movie?) {
        guard !advancing else { return }
        guard let movie, advance(from: movie, rate: movie.rate, direction) else { NSSound.beep(); return }
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { setStatus("Login item: \(error.localizedDescription)") }
        refresh()
    }

    @discardableResult
    func run(_ body: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let source = "with timeout of 5 seconds\ntell application id \"\(quickTimeID)\"\n\(body)\nend tell\nend timeout"
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            NSLog("AppleScript error: %@", error)
            if error[NSAppleScript.errorNumber] as? Int == -1743 {
                setStatus("Allow QuickTime in Privacy & Security > Automation")
            }
            return nil
        }
        return result
    }

    func movies() -> [Movie]? {
        // QuickTime answers about one request per screen refresh, so ask for everything at once.
        // Recordings and unsaved documents have no file; the try skips them.
        guard let result = run("""
            set out to {}
            set names to {}
            set ids to {}
            repeat with r in (get properties of documents)
              try
                set end of out to {POSIX path of (file of r), current time of r, duration of r, playing of r, looping of r, presenting of r, muted of r, audio volume of r, rate of r}
                set end of names to name of r
              end try
            end repeat
            if names is not {} then
              -- one request: separate lists of ids and names can mismatch while a window opens
              repeat with w in (get properties of windows)
                repeat with j from 1 to count names
                  if item j of names is name of w then
                    set end of ids to {id of w, j}
                    exit repeat
                  end if
                end repeat
              end repeat
            end if
            return {out, ids}
            """), let list = result.atIndex(1), let ids = result.atIndex(2) else { return nil }
        let all: [Movie?] = (0..<list.numberOfItems).map { i in
            guard let r = list.atIndex(i + 1), r.numberOfItems == 9, let path = r.atIndex(1)?.stringValue else { return nil }
            func num(_ k: Int) -> Double { r.atIndex(k)?.doubleValue ?? 0 }
            func flag(_ k: Int) -> Bool { r.atIndex(k)?.booleanValue ?? false }
            return Movie(path: path, time: num(2), duration: num(3), playing: flag(4), looping: flag(5),
                         presenting: flag(6), muted: flag(7), volume: num(8), rate: num(9))
        }
        // Pairs of window number and movie index, front window first.
        var videos: [Int: Movie] = [:]
        var front: Movie?
        for i in 0..<ids.numberOfItems {
            guard let pair = ids.atIndex(i + 1), let id = pair.atIndex(1)?.int32Value,
                  let index = pair.atIndex(2)?.int32Value, let movie = all[Int(index) - 1] else { continue }
            videos[Int(id)] = movie
            front = front ?? movie
        }
        overlay.videos = videos
        frontMovie = front
        return all.compactMap { $0 }
    }

    func tick() {
        guard !advancing else { return }
        // Asking QuickTime questions mid-drag would stall the controls.
        if overlay.mouseDown && (overlay.moving || overlay.panel.isVisible) { return }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: quickTimeID).isEmpty else {
            overlay.videos = [:]
            frontMovie = nil
            return
        }
        // A click handled while QuickTime was answering may have started a change already.
        guard let now = movies(), !advancing, enabled || repeatVideo else { return }
        // Ended = was playing at the last check, now stopped at the very end. A manual pause is ignored.
        let ended = now.first { m in
            lastPlaying[m.path] != nil && !m.playing && !m.looping && m.duration > 0 && m.time >= m.duration - 0.15
        }
        let previousRate = ended.flatMap { lastPlaying[$0.path]?.rate } ?? 1
        lastPlaying = Dictionary(now.filter(\.playing).map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        guard let ended else { return }
        if repeatVideo { replay(ended, rate: previousRate) }
        else if enabled { advance(from: ended, rate: previousRate) }
    }

    func replay(_ movie: Movie, rate: Double) {
        run("""
            repeat with d in (get documents)
              try
                if POSIX path of (file of d as alias) is \(quoted(movie.path)) then
                  set current time of d to 0
                  play d
                  \(rate > 0 && rate != 1 ? "set rate of d to \(rate)" : "")
                  exit repeat
                end if
              end try
            end repeat
            """)
    }

    /// Returns false when there is no video in that direction.
    @discardableResult
    func advance(from old: Movie, rate: Double, _ direction: Direction = .next) -> Bool {
        do {
            guard let url = try playlist.neighbor(of: old.path, direction) else { return false }
            return play(url, replacing: old, rate: rate, picked: false)
        } catch {
            NSLog("Cannot read folder: %@", "\(error)")
            setStatus("Can't read the video's folder (check Files & Folders)")
            return false
        }
    }

    @discardableResult
    func play(_ next: URL, replacing old: Movie, rate: Double, picked: Bool) -> Bool {
        if next.lastPathComponent == URL(fileURLWithPath: old.path).lastPathComponent {
            replay(old, rate: rate)
            return true
        }
        playlist.willPlay(next, after: old.path, picked: picked)
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: quickTimeID) else { return false }
        advancing = true
        let front = NSWorkspace.shared.frontmostApplication
        workingApp = front?.bundleIdentifier == quickTimeID ? nil : front
        keepFocusUntil = Date().addingTimeInterval(4)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = workingApp == nil
        // Opening through NSWorkspace also gives sandboxed QuickTime access to the file.
        NSWorkspace.shared.open([next], withApplicationAt: app, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error {
                    NSLog("Cannot open next video: %@", "\(error)")
                    self.advancing = false
                }
            }
        }
        // Don't wait for the callback above: it arrives well after the window is on screen.
        start(next, replacing: old, rate: rate, attempts: 200)
        return true
    }

    func start(_ next: URL, replacing old: Movie, rate: Double, attempts: Int) {
        guard advancing else { return }   // opening failed
        func names(_ url: URL) -> String {   // window titles may hide the extension
            "{" + quoted(url.lastPathComponent) + ", " + quoted(FileManager.default.displayName(atPath: url.path)) + "}"
        }
        // QuickTime can't load a new file into an existing window, so put the new window
        // exactly where the old one is, start it, and only then close the old one.
        let done = run("""
            set oldID to missing value
            set newID to missing value
            -- one request: separate lists of ids and names can mismatch while a window opens
            repeat with w in (get properties of windows)
              if \(names(URL(fileURLWithPath: old.path))) contains (name of w) then
                set oldID to id of w
                set oldBounds to bounds of w
              else if \(names(next)) contains (name of w) then
                set newID to id of w
                set d to document of w
              end if
            end repeat
            if newID is missing value then return false
            -- never press play on anything but the next video
            if POSIX path of (file of d as alias) is \(quoted(old.path)) then return false
            if oldID is not missing value and \(!old.presenting) then
              try
                set {x1, y1, x2, y2} to oldBounds
                set {w, h} to natural dimensions of d
                -- same corner and width; height follows the new video's shape
                set bounds of window id newID to {x1, y1, x2, y1 + (round ((x2 - x1) * h / w))}
              end try
            end if
            if duration of d is 0 then return false
            \(old.presenting ? "if not (presenting of d) then present d" : "")
            play d
            \(rate > 0 && rate != 1 ? "set rate of d to \(rate)" : "")
            \(old.volume != 1 ? "set audio volume of d to \(old.volume)" : "")
            \(old.muted ? "set muted of d to true" : "")
            repeat with od in (get documents)
              try
                if POSIX path of (file of od as alias) is \(quoted(old.path)) then
                  close od saving no
                  exit repeat
                end if
              end try
            end repeat
            return playing of d
            """)?.booleanValue ?? false
        guard done else {
            if attempts > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    self.start(next, replacing: old, rate: rate, attempts: attempts - 1)
                }
            } else {
                setStatus("QuickTime couldn't open \(next.lastPathComponent)")
                advancing = false
            }
            return
        }
        setStatus(nil)
        advancing = false
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
