import AppKit
import GazeCore
import SwiftUI

final class Brain: NSObject, ObservableObject, NSApplicationDelegate, NSWindowDelegate {
    enum Step { case start, ready, learning, learned, running }
    @Published var step = Step.start; @Published var problem: String?; @Published var faceSeen = false; @Published var distance = ""; @Published var miss = 0.0; @Published var lowMiss = 0.0; @Published var control = false; @Published var byRest = false; @Published var headToo = true; @Published var keep = false; var blink = Blink(usual: 0.3)
    static let rehearsal = CommandLine.arguments.contains("--rehearse"); let mouseTest = CommandLine.arguments.contains("--mouse"), camera = Camera(); var window: NSWindow!, dotsWindow: NSWindow?, dots: DotsView?, panel: NSWindow?, overlay: OverlayView?, menu: NSStatusItem!, model: GazeModel?, pilot: Pilot?, steady = Steady(), hands: Hands!
    var screen: NSScreen { NSScreen.screens.first! }; var scale = 50.0, area = CGSize(width: 28, height: 17), lastSeen = 0.0, held = 0.0, monitors: [Any] = [], timers: [Timer] = [], before: NSRunningApplication?

    func applicationDidFinishLaunching(_ n: Notification) {
        let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID, mm = CGDisplayScreenSize(id).width; scale = Double(screen.frame.width) / (mm > 50 ? mm / 10 : 28.6); area = CGSize(width: screen.frame.width / scale, height: screen.frame.height / scale); hands = Hands(scale: scale, screen: CGRect(origin: .zero, size: screen.frame.size))
        let bar = NSMenu(), app = NSMenuItem(), sub = NSMenu(); sub.addItem(withTitle: "Quit Look", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); app.submenu = sub; bar.addItem(app); NSApp.mainMenu = bar
        menu = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength); menu.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Look"); let m = NSMenu(); m.addItem(withTitle: "Stop eye control", action: #selector(stop), keyEquivalent: "").target = self; m.addItem(withTitle: "Show Look", action: #selector(show), keyEquivalent: "").target = self; m.addItem(.separator()); m.addItem(withTitle: "Quit Look", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""); menu.menu = m
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 580, height: min(820, screen.visibleFrame.height - 8)), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false); window.titlebarAppearsTransparent = true; window.appearance = NSAppearance(named: .darkAqua); window.backgroundColor = Ink.night; window.isMovableByWindowBackground = true; window.titleVisibility = .hidden; window.title = "Look"; window.isReleasedWhenClosed = false; window.delegate = self; window.contentView = NSHostingView(rootView: StartView(b: self)); window.center(); if !Self.rehearsal { show() }
        camera.onEyes = { [weak self] e, t in self?.eyes(e, t) }; control = Hands.allowed(ask: false); timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in let c = Hands.allowed(ask: false); if c != self.control { self.control = c } })
        if mouseTest { miss = 2; step = .learned }
        if CommandLine.arguments.contains("--window-check") { // does the guide really stay on the screen while another app is in front?
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.run() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { let me = Int(ProcessInfo.processInfo.processIdentifier), all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [], mine = all.filter { $0[kCGWindowOwnerPID as String] as? Int == me && ($0[kCGWindowLayer as String] as? Int ?? 0) >= 1000 }, back = NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier; print(mine.count == 1 && back ? "ok   guide stays on screen, other app in front" : "FAIL guide windows \(mine.count), other app in front \(back)"); exit(mine.count == 1 && back ? 0 : 1) } }
    }
    @objc func show() { if Self.rehearsal { return }; window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return true }
    func applicationWillTerminate(_ n: Notification) { camera.stop() }
    func turnOn() { problem = nil; camera.start { p in self.problem = p; if p == nil { self.step = .ready } } }

    // ---- every camera picture arrives here ----
    private var settle: ((EyeSample, Double) -> Void)?
    private func eyes(_ e: EyeSample?, _ t: Double) {
        if let e { lastSeen = t; nose = e.nose; if let lids { openNow = lids.open(e) }; if !faceSeen { faceSeen = true }; let d = e.faceWidth < 0.075 ? "Come a little closer" : e.faceWidth > 0.19 ? "Move back a little" : ""; if d != distance { distance = d }; dots?.seat = Seat(seen: true, x: e.head.x, y: e.head.y, wide: e.faceWidth) } else if t - lastSeen > 0.6 { if faceSeen { faceSeen = false }; dots?.seat.seen = false }
        guard let e else { overlay?.lost = t - lastSeen > 0.6; overlay?.refresh(); return }; overlay?.lost = false; if step == .running { overlay?.eyesShut = blink.closed ? 1 : 0 }
        settle?(e, t); guard step == .running, let model else { return }; let open = lids?.open(e) ?? 1; lastOpen = open; if lids != nil, blink.add(open, t) { ask(before: 0.25) } else if !blink.closed { gaze(steady.add(model.look(e), t), t, nose: e.nose) }
    }

    // ---- learning ----
    func learn() {
        let w = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false), v = KeyWindowView.make(w, k: scale); dotsWindow = w; dots = v; v.onEscape = { [weak self] in self?.endDots(.ready) }; w.level = .screenSaver; w.isReleasedWhenClosed = false; if !Self.rehearsal { NSApp.presentationOptions = [.hideDock, .hideMenuBar]; w.makeKeyAndOrderFront(nil); w.makeFirstResponder(v) }; step = .learning
        // first the person is found, then it starts by itself: somebody who can't use the hands has nothing to press
        let a = area, places = Places.still(a).shuffled(); v.part = 0; var held = 0.0, gone = false; let go = { [weak self, weak v] in guard let self, let v, !gone else { return }; gone = true; self.glide?.invalidate(); v.onGo = nil; v.part = 1; v.restart(); v.words = "Look at each dot"; v.small = "Keep your eyes on it until it moves to a new place."; v.needsDisplay = true; begin() }
        v.onGo = { [weak v] in if v?.seat.seen == true { go() } }; glide = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak v] _ in guard let v else { return }; held = v.seat.good ? held + 0.1 : max(0, held - 0.2); v.ready = max(0, (held - 0.6) / (Self.rehearsal ? 0.4 : 5)); if v.ready >= 1 { go() } }
        func begin() { DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in guard let self, self.step == .learning else { return }; v.words = ""; v.small = ""
            self.watch(places, []) { still in self.follow(0, []) { moved in self.shutEyes { shut in v.part = 4; v.restart(); v.words = "Learning your eyes"; v.small = "A few seconds. You can look around."; v.needsDisplay = true
                var all = still.enumerated().flatMap { i, g in g.1.map { ($0, g.0, i) } } + moved; let lids = Lids(open: all.map(\.0), shut: shut); self.lids = lids; all = all.filter { (lids?.open($0.0) ?? 1) > (lids?.level ?? 0.5) }
                DispatchQueue.global(qos: .userInitiated).async { let more = all + (Self.rehearsal ? [] : Practice.earlier()), m = GazeModel(more.map(\.0), at: more.map(\.1), dots: more.map(\.2), width: a.width); DispatchQueue.main.async { guard self.step == .learning else { return }; guard let m else { self.problem = "I could not see your eyes well enough. Try more light on your face."; return self.endDots(.ready) }; self.model = m; self.measure(Practice(samples: all.map(\.0), spots: all.map(\.1), dots: all.map(\.2), checkSamples: [], checkSpots: [], width: a.width)) } } } } } } }
    }
    /// A dot that glides over the whole screen, three times, each time from a slightly different seat.
    private func follow(_ leg: Int, _ got: [(EyeSample, Spot, Int)], _ done: @escaping ([(EyeSample, Spot, Int)]) -> Void) {
        guard step == .learning, let v = dots else { return }; guard leg < 3 else { return done(got) }; let path = Places.path(area, leg: leg); v.spot = nil; v.part = 2; v.leg = leg; v.restart(); v.words = ["Now follow the moving dot", "Move a little closer and to the left", "Now sit back and a little to the right"][leg]; v.small = leg == 0 ? "Keep your eyes right on it, all the way." : "About a hand's width. Then follow the dot again."; v.needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + (leg == 0 ? 3 : 2.4)) { [weak self] in guard let self, self.step == .learning else { return }; v.words = ""; v.small = ""; var kept = got; let from = CACurrentMediaTime() + 0.9; v.spot = path[0]; v.shrink = 0.5; v.needsDisplay = true
            self.glide = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] timer in guard let self, self.step == .learning else { return timer.invalidate() }; if let s = Places.along(path, CACurrentMediaTime() - from) { v.spot = s; v.needsDisplay = true } else { timer.invalidate(); self.settle = nil; self.follow(leg + 1, kept, done) } }
            // the eyes run about a tenth of a second behind a moving dot
            self.settle = { e, t in let now = CACurrentMediaTime(), seen = abs(now - t) < 0.5 ? t : now - 0.05, q = seen - 0.1 - from; if q > 0, let s = Places.along(path, q) { kept.append((e, s, 100 * (leg + 1) + Int(q / 2.5))) } } }
    }
    private var glide: Timer?
    /// Two seconds with the eyes shut, so a long blink can be told apart later. A sound says when to open them.
    private func shutEyes(_ done: @escaping ([EyeSample]) -> Void) {
        guard let v = dots else { return }; v.spot = nil; v.part = 3; v.restart(); v.words = "Now close your eyes"; v.small = "Keep them closed until you hear a sound."; v.needsDisplay = true; var kept: [EyeSample] = []; let from = CACurrentMediaTime() + 2.2
        settle = { e, _ in if CACurrentMediaTime() > from { kept.append(e) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) { [weak self] in guard let self, self.step == .learning else { return }; self.settle = nil; NSSound(named: "Glass")?.play(); done(kept) }
    }
    /// New dots that were not used for learning, so the result is honest.
    private func measure(_ practice: Practice) {
        let a = area, v = dots!; v.part = 4; v.restart(); v.words = "Now a quick check"; v.small = "The same dots game, only shorter."; v.needsDisplay = true; let places = Places.check(a).shuffled()
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.rehearsal ? 1.2 : 2.2)) { [weak self] in guard let self, self.step == .learning else { return }; v.words = ""; v.small = ""; self.watch(places, []) { got in let far = got.compactMap { g -> Double? in guard !g.1.isEmpty else { return nil }; let l = g.1.map(self.model!.look), n = Double(l.count); return Spot(l.reduce(0) { $0 + $1.x } / n, l.reduce(0) { $0 + $1.y } / n).far(g.0) }; self.miss = far.isEmpty ? 3 : far.reduce(0, +) / Double(far.count); let low = zip(got.filter { !$0.1.isEmpty }, far).filter { $0.0.0.y > a.height * 0.85 }.map(\.1); self.lowMiss = low.isEmpty ? 0 : low.reduce(0, +) / Double(low.count); self.lessons = Lessons(); let t = CACurrentMediaTime()
            for g in got where !g.1.isEmpty { let l = g.1.map(self.model!.look), n = Double(l.count); self.lessons.learn(Spot(l.reduce(0) { $0 + $1.x } / n, l.reduce(0) { $0 + $1.y } / n), g.0, t, fuzz: 0.8) }      // measured first, then learned from too
            if self.keep { var p = practice; p.checkSamples = got.flatMap(\.1); p.checkSpots = got.flatMap { g in g.1.map { _ in g.0 } }; self.problem = p.save() ? nil : "The practice could not be saved." }; self.finish() } }
    }
    /// Shows how close it is, and the first time goes straight on to the lesson.
    private func finish() { guard let v = dots, !Self.rehearsal else { return endDots(.learned) }; let teach = !UserDefaults.standard.bool(forKey: "taught") && miss < 3.2; v.spot = nil; v.part = 5; v.miss = miss; v.words = teach ? "Next, four small tasks to try it out" : ""; v.needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in guard let self, self.step == .learning, self.dots === v else { return }; self.endDots(.learned); if teach { self.run(lesson: true) } }
    }
    private func watch(_ left: [Spot], _ got: [(Spot, [EyeSample])], _ done: @escaping ([(Spot, [EyeSample])]) -> Void) {
        guard step == .learning, let v = dots else { return }; guard let s = left.first else { settle = nil; return done(got) }; var kept: [EyeSample] = [], start: Double?; v.spot = s; v.shrink = 0; v.needsDisplay = true
        settle = { [weak self] e, t in if start == nil { start = t }; let d = t - start!; v.shrink = min(1, d / 0.7); v.needsDisplay = true; if d > 0.75 { kept.append(e) }; let long = 1.7
            if (d > long && kept.count >= 14) || d > long + 2.7 { self?.settle = nil; self?.watch(Array(left.dropFirst()), got + [(s, kept)], done) } }
    }
    private func endDots(_ to: Step) { settle = nil; glide?.invalidate(); dotsWindow?.orderOut(nil); dotsWindow = nil; dots = nil; NSApp.presentationOptions = []; step = to; show() }

    // ---- control ----
    /// `lesson` runs the same controls on a page of Look's own, where nothing real can be pressed. It needs no permission.
    func run(lesson: Bool = false) {
        guard lesson || Self.rehearsal || mouseTest || Hands.allowed(ask: true) else { return }; let p = Pilot(size: area, miss: miss); p.restPresses = byRest; p.steers = headToo; p.lessons = lessons; blink = Blink(usual: (lids?.level ?? 0.53) / 0.53); pilot = p; steady = Steady(); let w: NSWindow = lesson ? KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false) : NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.level = .screenSaver; w.ignoresMouseEvents = !lesson; w.hidesOnDeactivate = false; w.canHide = lesson; w.hasShadow = false; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; let v = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size)); v.pilot = p; v.k = scale; if lesson { let l = Lesson(area, rest: byRest, head: headToo); v.lesson = l; p.targets = l.targets }; v.onClick = { [weak self] q in self?.click(q) }; w.contentView = v; panel = w; overlay = v; step = .running; if Self.rehearsal { return }; window.orderOut(nil)
        if lesson { UserDefaults.standard.set(true, forKey: "taught"); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); monitors = [NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] e in guard let self else { return e }; if e.type == .keyDown { self.optionAt = 0; if e.keyCode == 53 { self.stop() }; return nil }; if [58, 61].contains(e.keyCode) { if e.modifierFlags.contains(.option) { self.optionAt = CACurrentMediaTime() } else if CACurrentMediaTime() - self.optionAt < 0.5 { self.ask() } }; return nil }].compactMap { $0 } } else { NSApp.hide(nil); w.orderFrontRegardless() }
        if !lesson { monitors = [NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] e in guard let self, [58, 61].contains(e.keyCode) else { return }; if e.modifierFlags.contains(.option) { self.optionAt = CACurrentMediaTime() } else if CACurrentMediaTime() - self.optionAt < 0.5 { self.ask() } }, NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] e in self?.optionAt = 0; if e.keyCode == 53, let self, CACurrentMediaTime() - self.hands.lastOwn > 0.25 { self.stop() } }, NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .scrollWheel]) { [weak self] e in guard let self, !self.mouseTest, CACurrentMediaTime() - self.hands.lastOwn > 0.5 else { return }; if e.type == .leftMouseDown { let q = NSEvent.mouseLocation; self.pilot?.clicked(Spot(q.x / self.scale, (self.screen.frame.height - q.y) / self.scale), CACurrentMediaTime()) }; self.held = CACurrentMediaTime() + 1; self.pilot?.rest.clear() }].compactMap { $0 }
        timers.append(Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in guard let self, let p = self.pilot, p.mode == .point, !p.paused else { return }; self.hands.find { if self.pilot?.mode == .point { self.pilot?.targets = $0 } } }) }
        timers.append(Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in self?.followMouse() })
        if mouseTest { timers.append(Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in guard let self else { return }; let q = NSEvent.mouseLocation; self.gaze(Spot(q.x / self.scale, (self.screen.frame.height - q.y) / self.scale), CACurrentMediaTime()) }) }
    }
    var nose = Spot(0, 0), openNow = 1.0      // for the eyes in the window
    var lessons = Lessons(), optionAt = 0.0, lastOpen = 0.0, lids: Lids?, done: [Act] = []
    /// A long blink or a tap on the Option key.
    private func ask(before: Double = 0) { guard step == .running, let p = pilot else { return }; act(p.pressNow(before: before)); overlay?.refresh() }
    private var mouse: Spot { let q = NSEvent.mouseLocation; return Spot(q.x / scale, (screen.frame.height - q.y) / scale) }
    private var lastMouse = Spot(-1, -1)
    /// The mouse always works too. Over one of Look's own buttons the click is ours; anywhere else it goes to the app below.
    private func followMouse() {
        guard step == .running, let p = pilot, let v = overlay, !mouseTest else { return }; let m = mouse, t = CACurrentMediaTime()
        if lastMouse.x >= 0, m.far(lastMouse) > 0.05, t - hands.lastOwn > 0.5 { held = t + 1; p.rest.clear() }; lastMouse = m
        if t < held { p.near(m, t) }; let ours = (p.mode != .point && !(p.mode == .type && p.page == .mac)) || p.button(at: m) != nil; if v.lesson == nil, panel?.ignoresMouseEvents == ours { panel?.ignoresMouseEvents = !ours }
        let on: Spot? = t < held ? m : nil; if on != v.pointer { v.pointer = on; v.refresh() }
    }
    private func click(_ q: Spot) { guard step == .running, let p = pilot else { return }; let t = CACurrentMediaTime(), was = p.words.text; p.clicked(q, t); held = t + 1; if overlay?.lesson != nil, p.mode == .point, p.button(at: q) == nil, let x = p.targets.first(where: { $0.far(q) < 0.1 }) { act([.press(x)]) } else { act(p.pick(q, t)) }; if p.words.text != was { NSSound(named: "Tink")?.play() }; overlay?.refresh() }
    private func gaze(_ s: Spot, _ t: Double, nose: Spot? = nil) {
        guard step == .running, let p = pilot else { return }; p.watch(s, CACurrentMediaTime()); guard CACurrentMediaTime() > held else { return }; let was = p.words.text
        act(p.add(s, t, nose: nose)); if let l = overlay?.lesson, l.late(CACurrentMediaTime()) { p.wake(); p.go(.point); p.targets = l.targets; if l.over { close(l) } }; if p.words.text != was { NSSound(named: "Tink")?.play() }; overlay?.refresh()
    }
    private func act(_ acts: [Act]) { guard let p = pilot else { return }; if Self.rehearsal { done += acts; if overlay?.lesson == nil { return } }
        if let l = overlay?.lesson { for a in acts { if case .press(let x) = a { overlay?.pulse(x.box) }; let good = l.did(a); NSSound(named: good ? "Glass" : "Tink")?.play(); p.targets = l.targets }; if p.mode != .point { p.go(.point); p.targets = l.targets }; if l.over { close(l) }; return }
        for a in acts { switch a { case .press(let x): overlay?.pulse(x.box); p.targets = []; hands.press(x); case .insert(let x): hands.insert(sentence(x)); case .scroll(let d): hands.scroll(d); case .speak(let x): hands.speak(sentence(x)); case .key(let x): hands.key(x); case .paused: break }; NSSound(named: "Tink")?.play() }
    }
    private func close(_ l: Lesson) { DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in if self?.overlay?.lesson === l { self?.stop() } } }
    @objc func stop() { guard step == .running else { return }; monitors.forEach(NSEvent.removeMonitor); monitors = []; timers.dropFirst().forEach { $0.invalidate() }; timers = Array(timers.prefix(1)); panel?.orderOut(nil); panel = nil; overlay = nil; if let p = pilot { lessons = p.lessons; if !mouseTest { miss = p.miss } }; pilot = nil; step = .learned; show() }
    func windowWillClose(_ n: Notification) { if step != .running && step != .learning { NSApp.terminate(nil) } }
}
final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true } }
enum KeyWindowView { static func make(_ w: NSWindow, k: Double) -> DotsView { let v = DotsView(frame: CGRect(origin: .zero, size: w.frame.size)); v.k = k; w.contentView = v; return v } }

struct StartView: View {
    @ObservedObject var b: Brain
    static let paper = Color(Ink.paper), dim = Color(Ink.c(0xb5cdca)), night = Color(Ink.night), coral = Color(Ink.coral), ink = Color(Ink.ink)
    var now: Int { b.step == .start || !b.faceSeen && b.miss == 0 ? 0 : b.miss == 0 ? 1 : b.control ? 3 : 2 }
    var body: some View {
        VStack(spacing: 0) {
            Group { if EyesView.still { GeometryReader { g in let u = EyesScene.unit(g.size); if let i = EyesPen.shared?.picture(EyesScene(size: g.size, centre: CGPoint(x: g.size.width / 2 - 0.235 * u, y: g.size.height * 0.52), unit: u, look: SIMD3(1.4, -2.2, 2.6)), 2) { Image(decorative: i, scale: 2) } } } else if EyesPen.shared != nil { EyesView(b: b) } else { Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().padding(50) } }
                .frame(width: 580).frame(minHeight: 120, maxHeight: .infinity).overlay(alignment: .bottom) { LinearGradient(colors: [Self.night.opacity(0), Self.night], startPoint: .top, endPoint: .bottom).frame(height: 60).allowsHitTesting(false) }
            VStack(alignment: .leading, spacing: 10) {
                row(0, "Camera", b.step == .start ? "Pictures are measured and thrown away at once. Nothing is saved or sent unless you ask." : b.faceSeen ? (b.distance.isEmpty ? "I can see your eyes." : b.distance + ".") : "I can't see your face yet.", b.step != .start && b.faceSeen) { if b.step == .start { act("Turn on", now == 0) { b.turnOn() } } }
                row(1, "Learn my eyes", b.miss > 0 ? result : "Follow a red dot for about two minutes.", b.miss > 0) { if b.step != .start { act(b.miss > 0 ? "Again" : "Begin", now == 1) { b.learn() }.disabled(!b.faceSeen).opacity(b.faceSeen ? 1 : 0.5) } }
                row(2, "Allow control", b.control ? "Look can press buttons and type for you." : "macOS will ask you to turn on Look under Accessibility.", b.control) { if !b.control { act("Allow", now == 2) { _ = Hands.allowed(ask: true) } } }
                VStack(spacing: 10) {
                    pick("Press with", [("Long blink or Option", false), ("Resting my eyes", true)], $b.byRest)
                    pick("Small buttons", [("Eyes, then head turn", true), ("Eyes only", false)], $b.headToo)
                }.padding(.top, 8)
                HStack(alignment: .top, spacing: 16) { VStack(alignment: .leading, spacing: 2) { Text("Save my practice on this Mac").font(Face.ui(16, 600)); Text("Small pictures of your eyes and the middle of your face, so each new practice adds to the last three. Never sent.").font(Face.ui(14)).foregroundStyle(Self.dim).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0); Toggle("Save my practice on this Mac", isOn: $b.keep).labelsHidden().toggleStyle(.switch).tint(Self.coral) }.padding(.vertical, 6)
                if let p = b.problem { Label(p, systemImage: "exclamationmark.triangle.fill").font(Face.ui(15, 600)).foregroundStyle(Color(Ink.c(0xffb39f))).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: 10) { Button { b.run() } label: { Text("Start").font(Face.ui(21, 750)).frame(maxWidth: .infinity).padding(.vertical, 14).background(able ? Self.coral : Self.paper.opacity(0.10)).foregroundStyle(able ? Self.ink : Self.dim).clipShape(RoundedRectangle(cornerRadius: 12)) }.buttonStyle(Sink()).disabled(!able)
                    if b.miss > 0 { Button { b.run(lesson: true) } label: { Text("Show me how").font(Face.ui(18, 700)).padding(.horizontal, 22).padding(.vertical, 16).background(Self.paper.opacity(0.14)).clipShape(RoundedRectangle(cornerRadius: 12)) }.buttonStyle(Sink()) } }
                Text(b.headToo ? "Wrong button lit up? Keep looking and turn your head a little towards the right one. Press Esc to stop." : "Stop at any time: press Esc. If it is a little off, click where you look and it learns.").font(Face.ui(14)).foregroundStyle(Self.dim).fixedSize(horizontal: false, vertical: true)
            }.padding(EdgeInsets(top: 0, leading: 28, bottom: 24, trailing: 28)).fixedSize(horizontal: false, vertical: true)
        }.frame(width: 580).frame(maxHeight: .infinity).background(Self.night).foregroundStyle(Self.paper).environment(\.colorScheme, .dark).ignoresSafeArea().animation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .spring(duration: 0.4), value: now)
    }
    var able: Bool { b.step == .learned && (b.control || b.mouseTest) }
    var result: String { let m = String(format: "%.1f cm", b.miss), low = b.lowMiss > b.miss * 1.3 ? String(format: " Bottom: %.1f cm.", b.lowMiss) : ""; return "Usual miss: \(m)." + low + (b.miss < 2 ? " That is good." : b.miss < 3.2 ? " Fine for big keys; small buttons need a second look." : " Too far. Try again with more light and a steadier head.") }
    /// The step that comes next is the only bright one.
    func row<A: View>(_ i: Int, _ t: String, _ s: String, _ done: Bool, @ViewBuilder _ a: () -> A) -> some View { let on = now == i
        return HStack(spacing: 14) {
            Image(systemName: done ? "checkmark" : ["camera.fill", "eye.fill", "hand.point.up.left.fill"][i]).font(.system(size: 16, weight: .bold)).frame(width: 38, height: 38).background(done ? Color(Ink.mint) : on ? Self.coral : Self.paper.opacity(0.12), in: Circle()).foregroundStyle(done || on ? Self.ink : Self.dim).contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) { Text(t).font(Face.ui(18, 700)); Text(s).font(Face.ui(15)).foregroundStyle(on ? Color(Ink.mint) : Self.dim).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 8); a()
        }.padding(.horizontal, 14).padding(.vertical, 11).background(on ? Color(Ink.glass) : Self.paper.opacity(0.05), in: RoundedRectangle(cornerRadius: 16)) }
    func act(_ t: String, _ on: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Text(t).font(Face.ui(16, 700)).padding(.horizontal, 18).padding(.vertical, 9).background(on ? Self.coral : Self.paper.opacity(0.14), in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(on ? Self.ink : Self.paper) }.buttonStyle(Sink()) }
    func pick(_ t: String, _ of: [(String, Bool)], _ v: Binding<Bool>) -> some View { HStack { Text(t).font(Face.ui(16, 600)); Spacer(); HStack(spacing: 3) { ForEach(of, id: \.0) { o in let on = v.wrappedValue == o.1; Button { v.wrappedValue = o.1 } label: { Text(o.0).font(Face.ui(15, on ? 700 : 500)).padding(.horizontal, 13).padding(.vertical, 7).background(on ? Color(Ink.mint) : .clear, in: RoundedRectangle(cornerRadius: 9)).foregroundStyle(on ? Self.ink : Self.paper).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []) } }.padding(3).background(Self.paper.opacity(0.08), in: RoundedRectangle(cornerRadius: 12)).accessibilityElement(children: .contain).accessibilityLabel(t) } }
}
struct Sink: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.96 : 1).brightness(c.isPressed ? -0.06 : 0).animation(.easeOut(duration: 0.12), value: c.isPressed) } }

let app = NSApplication.shared, brain = Brain()
/// The whole app with a drawn face instead of the camera, and nothing shown or pressed: learn, measure, type a word, press with a long blink.
final class Rehearsal { let b: Brain, reader = EyeReader(), word = Array("hi"), from = CACurrentMediaTime(); var shut = false, stage = 0, since = 0.0, at: Spot?, said = "", clicks = false, trace: [String] = [], task: [Int: Double] = [:], seen = 0.0
    init(_ b: Brain) { self.b = b; b.step = .ready; b.learn(); Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [self] _ in tick() } }
    func end(_ ok: Bool, _ s: String) -> Never { print(ok ? "ok   rehearsal" : "FAIL rehearsal", s); exit(ok ? 0 : 1) }
    func tick() { let t = CACurrentMediaTime(); if t - from > 190 { end(false, "too slow at stage \(stage), step \(b.step), \(b.problem ?? "")") }
        shut = b.dots?.words.contains("close your eyes") ?? false; if let s = b.dots?.spot { at = s }
        if b.step == .learned, stage == 0 { stage = 1; b.run(); b.pilot!.go(.type); since = t }
        if stage == 1, let p = b.pilot { let n = p.words.text.count; if n >= word.count { said = p.words.text; 
                func tap(_ id: String) { if let z = p.zones.first(where: { $0.id == id }), let v = b.overlay, let e = NSEvent.mouseEvent(with: .leftMouseDown, location: v.convert(CGPoint(x: z.box.midX * b.scale, y: z.box.midY * b.scale), to: nil), modifierFlags: [], timestamp: t, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { v.mouseDown(with: e) } }
                tap("done"); let one = p.mode == .finish; tap("keep"); clicks = one && p.mode == .type
                let g = Target(id: 1, name: "Open", box: CGRect(x: 9, y: 7, width: 3, height: 1)); p.go(.point); p.targets = [g]; stage = 2; since = t } else { let z = p.zones.first { $0.name == String(word[n]) }!; at = Spot(z.box.midX, z.box.midY) } }
        if stage == 2 { at = Spot(10.5, 7.5); let d = t - since; if d > 1.9 { trace.append(String(format: "%.2f:%.2f%@", d, b.lastOpen, b.pilot?.caught == nil ? "" : "c")) }; shut = (2.2..<2.9).contains(d); if d > 3.7 { let good = said == "hi" && clicks && b.done.count == 1; if good, task.isEmpty { b.stop(); b.run(lesson: true); b.overlay?.lesson.map { task = [$0.step: t] }; stage = 3; since = t; at = nil; shut = false; return }; end(good, "typed \(said), usual miss \(String(format: "%.2f", b.miss)) cm, the long blink pressed \(b.done.count) button, mouse clicks on Look's buttons \(clicks ? "work" : "FAIL"), \(Int(t - from)) s" + (good ? "" : " | \(b.pilot.map { "\($0.mode) \($0.note)" } ?? "") limit \(String(format: "%.2f", b.lids?.level ?? -1)) " + trace.joined(separator: " "))) } }
        // the four tasks: look at what each one asks for, blink when the button is caught
        if stage == 3, let p = b.pilot, let l = b.overlay?.lesson { if task[l.step] == nil { task[l.step] = t; seen = 0; shut = false }
            if l.over { end(true, "typed \(said), usual miss \(String(format: "%.2f", b.miss)) cm, the long blink works, mouse clicks work, and the four tasks took " + (0..<4).map { String(format: "%.0f", task[$0 + 1]! - task[$0]!) }.joined(separator: ", ") + " s, \(Int(t - from)) s in all") }
            if t - since > 90 || !l.wrong.isEmpty && l.wrong.hasPrefix("Let us") { end(false, "stuck on \(l.title) \(l.wrong) \(p.mode) \(p.caught?.name ?? "-") paused \(p.paused)") }
            switch l.step { case 0, 1: let g = l.targets.first { $0.name == (l.step == 0 ? "Hello" : "Open") }!; at = Spot(g.box.midX, g.box.midY); if p.caught?.name == g.name { if seen == 0 { seen = t } } else if t - seen > 1.5 { seen = 0 }; shut = seen > 0 && (0.7..<1.6).contains(t - seen); if seen > 0, t - seen > 3 { seen = 0 }
            default: let id = p.paused ? "pause" : !p.dialOpen ? "eye" : l.step == 2 ? "down" : "pause"; at = p.zones.first { $0.id == id }?.mid } }
        let s = at ?? Spot(b.area.width / 2, b.area.height / 2), j = { CGFloat.random(in: -1...1) }, q = t * 1.6, m = b.dots?.words.isEmpty == true && b.dots?.shrink == 0.5 ? 0.4 : 0, im = drawnPerson(s, Pose(x: 3 * sin(q) * m + 0.1 * j(), y: 1 + cos(q * 2) * m, far: 55 + 3 * cos(q) * m, yaw: 0.12 * sin(q * 2) * m, pitch: 0.09 * cos(q) * m), width: b.area.width, jitter: Spot(j() * 0.15, j() * 0.15), shut: shut)
        let g = CGContext(data: nil, width: im.width, height: im.height, bitsPerComponent: 8, bytesPerRow: im.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!; g.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height)); b.camera.onEyes?(reader.read(im, Grey(base: g.data!.assumingMemoryBound(to: UInt8.self), width: im.width, height: im.height, rowBytes: im.width)), t) } }
var rehearsal: Rehearsal?
if let i = CommandLine.arguments.firstIndex(of: "--draw") {                                  // draw each screen to a file, to check how it looks without using the screen
    let codes = "azxcvsf".map { c in "\(c) \(Hands.code(c).map { String($0) } ?? "MISSING")" }; print(codes.contains { $0.hasSuffix("G") } ? "FAIL" : "ok  ", "shortcut letters on this keyboard", codes.joined(separator: ", "))
    let dir = CommandLine.arguments[i + 1], k = 50.0, area = CGSize(width: 28.8, height: 18), size = CGSize(width: area.width * k, height: area.height * k)
    func save(_ v: NSView, _ n: String) { let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r); if let o = v as? OverlayView, let g = NSGraphicsContext(bitmapImageRep: r)?.cgContext { g.translateBy(x: 0, y: v.bounds.height); g.scaleBy(x: 1, y: -1); if let d = o.dial, !d.isHidden { g.saveGState(); g.translateBy(x: d.position.x, y: d.position.y); g.concatenate(d.affineTransform()); g.translateBy(x: -d.bounds.midX, y: -d.bounds.midY); d.render(in: g); g.restoreGState() }; for l in [o.near, o.edge, o.halo, o.ring, o.fill, o.dot, o.arrow] where !l.isHidden { g.saveGState(); g.setAlpha(CGFloat(l.opacity)); if l === o.dot { g.translateBy(x: l.position.x, y: l.position.y) }; l.render(in: g); g.restoreGState() } }; try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(n).png")) }
    func look(_ n: String, _ at: Spot, _ f: (Pilot) -> Void) { let p = Pilot(size: area, miss: 2.2), v = OverlayView(frame: CGRect(origin: .zero, size: size)); f(p); for j in 0..<20 { _ = p.add(at, Double(j) / 30) }; v.pilot = p; v.k = k; v.refresh(); save(v, n) }
    let t = ["Reply", "Reply all", "Forward", "Archive", "Delete"].enumerated().map { Target(id: $0, name: $1, box: CGRect(x: 8 + Double($0) * 2, y: 3, width: 1.6, height: 0.7)) }
    func spell(_ p: Pilot, _ t: String) { for c in t { if let k = Words.letters.firstIndex(of: c) { p.words.press(Words.letters.indices.map { $0 == k ? 0.999 : 0.00003 }) } else { p.words.put(String(c)) } } }
    func open(_ p: Pilot, _ page: Page) { p.go(.pages); let z = p.zones.first { $0.id == "page:" + page.rawValue }!; _ = p.pick(z.mid, 0) }
    look("point", Spot(10.6, 4)) { $0.targets = t }; look("near", Spot(13.6, 7.4)) { $0.targets = t }; look("serious", Spot(16.8, 3.6)) { $0.targets = t }; look("cards", Spot(14, 4)) { $0.go(.cards(t)) }; look("sure", Spot(23, 9)) { $0.go(.sure(t[4])) }; look("pages", Spot(14, 4)) { $0.go(.pages) }
    for (n, at) in [("dial", Spot(23.4, 6.4)), ("dial-type", Spot(22.4, 8)), ("dial-pause", Spot(27.6, 9))] { look(n, at) { p in p.targets = t; for i in 0..<14 { p.near(p.dial.c, Double(i) / 30 - 2) } } }
    look("paused", Spot(12, 9)) { p in p.targets = t; for i in 0..<14 { p.near(p.dial.c, Double(i) / 30 - 2) }; _ = p.pick(p.zones.last!.mid, 0) }
    look("type", Spot(11.2, 11)) { p in p.words.settle("please call my "); spell(p, "si"); p.go(.type) }; look("fixed", Spot(9, 8)) { p in spell(p, "say helo"); p.go(.type); _ = p.pick(p.zones.first { $0.letter == 27 }!.mid, 0) }
    look("numbers", Spot(8, 7)) { p in spell(p, "room 12, "); open(p, .numbers) }; look("whole", Spot(13, 11)) { p in spell(p, "send it to amal@"); open(p, .whole) }; look("smileys", Spot(20, 10)) { p in spell(p, "thank you "); open(p, .smileys) }; look("mac", Spot(16, 13)) { p in open(p, .mac) }
    look("finish", Spot(5, 6)) { p in p.words.settle("please call my sister "); p.go(.finish) }
    func guide(_ n: String, _ f: (DotsView) -> Void) { let d = DotsView(frame: CGRect(origin: .zero, size: size)); d.k = k; f(d); save(d, n) }
    guide("dots") { $0.spot = Spot(10, 9); $0.shrink = 0.5 }; guide("guide0") { $0.part = 0; $0.seat = Seat(seen: true, x: 1, y: 0, wide: 0.12); $0.ready = 0.6 }; guide("guide0-far") { $0.part = 0; $0.seat = Seat(seen: true, x: 9, y: 0, wide: 0.09) }; guide("guide0-none") { $0.part = 0 }
    for (n, q, leg, a, b) in [("guide1", 1, 0, "Look at each dot", "Keep your eyes on it until it moves to a new place."), ("guide2", 2, 0, "Now follow the moving dot", "Keep your eyes right on it, all the way."), ("guide2b", 2, 1, "Move a little closer and to the left", "About a hand's width. Then follow the dot again."), ("guide3", 3, 0, "Now close your eyes", "Keep them closed until you hear a sound.")] { guide(n) { $0.part = q; $0.leg = leg; $0.words = a; $0.small = b } }; guide("guide5") { $0.part = 5; $0.miss = 1.4; $0.words = "Next, four small tasks to try it out" }
    for i in 0...4 { let p = Pilot(size: area, miss: 1.6), v = OverlayView(frame: CGRect(origin: .zero, size: size)), l = Lesson(area, rest: false, head: true); l.step = i; p.targets = l.targets; for j in 0..<12 { _ = p.add(i == 0 ? Spot(14, 10.5) : i == 1 ? Spot(14.3, 10.5) : Spot(10, 14), Double(j) / 30) }; v.lesson = l; v.pilot = p; v.k = k; v.refresh(); save(v, "lesson\(i)") }
    brain.step = .ready; brain.faceSeen = true; let h = NSHostingView(rootView: StartView(b: brain)); h.frame = CGRect(x: 0, y: 0, width: 580, height: 820); let w = NSWindow(contentRect: h.frame, styleMask: .borderless, backing: .buffered, defer: false); w.contentView = h; h.layoutSubtreeIfNeeded(); save(h, "start"); exit(0)
}
app.delegate = brain; app.setActivationPolicy(Brain.rehearsal ? .accessory : .regular); if Brain.rehearsal { DispatchQueue.main.async { rehearsal = Rehearsal(brain) } }; app.run()
