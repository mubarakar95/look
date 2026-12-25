import AppKit
import SwiftUI
import GazeCore

enum Ink { static func c(_ h: Int, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
    static let ink = c(0x0d3138), paper = c(0xf7faf8), desk = c(0xdfece6), mint = c(0xcfe5dc), red = c(0xd9421f), coral = c(0xff6a48), rust = c(0xb94024), line = c(0x9fbcb5), soft = c(0x3f5f64), night = c(0x0b2e35), glass = c(0x1a5058) }

/// Atkinson Hyperlegible Next, made by the Braille Institute so that letters are hard to mix up. The system font takes over if it can't be read.
enum Face {
    private static let base: CTFontDescriptor? = { guard let u = Bundle.main.url(forResource: "hyperlegible", withExtension: "woff2") ?? Bundle.module.url(forResource: "hyperlegible", withExtension: "woff2"), let d = try? Data(contentsOf: u) else { return nil }; return (CTFontManagerCreateFontDescriptorsFromData(d as CFData) as? [CTFontDescriptor])?.first }()
    private static var kept: [String: NSFont] = [:]
    static func ns(_ size: CGFloat, _ weight: CGFloat = 600) -> NSFont { let id = "\(size) \(weight)"; if let f = kept[id] { return f }; let f: NSFont
        if let base { f = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithVariation(base, 2003265652 as CFNumber, weight), size, nil) as NSFont } else { f = .systemFont(ofSize: size, weight: weight > 650 ? .bold : weight > 500 ? .semibold : .regular) }; kept[id] = f; return f }
    static func ui(_ size: CGFloat, _ weight: CGFloat = 450) -> Font { Font(ns(size, weight) as CTFont) }
}
func write(_ s: String, in r: CGRect, size: CGFloat, weight: CGFloat = 650, color: NSColor = Ink.ink, lines: Int = 2, left: Bool = false) {
    guard !s.isEmpty else { return }; let p = NSMutableParagraphStyle(); p.alignment = left ? .left : .center; p.lineBreakMode = .byWordWrapping; var f = size, t = NSAttributedString(), b = CGRect.zero
    repeat { t = NSAttributedString(string: s, attributes: [.font: Face.ns(f, weight), .foregroundColor: color, .paragraphStyle: p]); b = t.boundingRect(with: CGSize(width: r.width, height: 9999), options: .usesLineFragmentOrigin); let widest = s.split(separator: " ").map { NSAttributedString(string: String($0), attributes: [.font: Face.ns(f, weight)]).size().width }.max() ?? 0; if b.height <= min(r.height, f * 1.4 * CGFloat(lines)) && widest <= r.width { break }; f -= 1 } while f > 11
    t.draw(with: CGRect(x: r.minX, y: r.midY - b.height / 2, width: r.width, height: b.height + 2), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
}
/// Capitals where a sentence starts, and for "I". Addresses and anything typed with Shift stay as they are.
func sentence(_ t: String) -> String { var out = "", up = true, word = ""
    func end() { var w = word; word = ""; guard !w.isEmpty else { return }; let low = w.lowercased(), odd = w.contains { "@/_\\:".contains($0) } || w.dropLast().contains("."); if low == "i" || low.hasPrefix("i'") { w = "I" + w.dropFirst() }; if up, !odd, let i = w.firstIndex(where: \.isLetter) { w.replaceSubrange(i...i, with: w[i].uppercased()) }; if w.contains(where: { $0.isLetter || $0.isNumber }) { up = false }; if let l = w.last(where: { !"\"')".contains($0) }), ".?!".contains(l) { up = true }; out += w }
    for c in t { if c == " " || c == "\n" { end(); if c == "\n" { up = true }; out.append(c) } else { word.append(c) } }; end(); return out }

/// Everything drawn over the screen while the eyes are in control. The mouse passes through it, except on Look's own buttons.
/// Buttons are redrawn only when something about them changes; the crosshair is a layer that the graphics chip moves smoothly in between.
final class OverlayView: NSView {
    var pilot: Pilot?, lesson: Lesson?, k = 50.0, lost = false, pointer: Spot?, onClick: ((Spot) -> Void)?, eyesShut = 0.0, turned = Spot(0, 0); private(set) var dial: DialLayer?, last = Spot(-99, -99); override var isFlipped: Bool { true }
    let near = CAShapeLayer(), edge = CAShapeLayer(), arrow = CAShapeLayer(), halo = CAShapeLayer(), ring = CAShapeLayer(), fill = CAShapeLayer(), dot = CAShapeLayer(); private var was = "", held: Int?? = nil
    override init(frame f: NSRect) { super.init(frame: f); wantsLayer = true
        for (l, c, w) in [(near, Ink.c(0x5fa99f), 4.0), (edge, Ink.ink, 4), (arrow, Ink.ink, 5)] { l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = w; l.lineCap = .round; l.lineJoin = .round; l.isHidden = true; l.shadowColor = Ink.paper.cgColor; l.shadowOpacity = 1; l.shadowRadius = 2; l.shadowOffset = .zero; layer?.addSublayer(l) }; near.lineDashPattern = [0.1, 11]
        for (l, c, w) in [(halo, Ink.paper, 8.0), (ring, Ink.coral, 4.0), (fill, Ink.red, 8.0)] { l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = w; l.lineCap = .round; l.isHidden = true; layer?.addSublayer(l) }
        fill.strokeEnd = 0; ring.shadowColor = Ink.ink.cgColor; ring.shadowOpacity = 0.35; ring.shadowRadius = 6; ring.shadowOffset = .zero; dot.path = CGPath(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8), transform: nil); dot.fillColor = Ink.coral.cgColor; dot.strokeColor = Ink.paper.cgColor; dot.lineWidth = 2; dot.isHidden = true; layer?.addSublayer(dot) }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { let q = convert(e.locationInWindow, from: nil); onClick?(Spot(q.x / k, q.y / k)) }
    private func px(_ b: CGRect) -> CGRect { CGRect(x: b.minX * k, y: b.minY * k, width: b.width * k, height: b.height * k) }
    private var here: Spot { guard let p = pilot else { return Spot(-99, -99) }; return p.steer.on ? p.place : p.rest.place }
    private var tell: String { guard let p = pilot else { return "" }; return lost ? "I can't see your eyes" : p.paused ? (lesson == nil ? "Paused. Nothing is pressed. Look at Start to go on." : "") : p.note }

    /// Call this after every reading. It moves the crosshair and redraws the buttons if they changed.
    func refresh() {
        guard let p = pilot else { return }; let at = here, on = p.button(at: pointer ?? at)
        let now = "\(p.mode)|\(p.zones.map { $0.id + $0.name })|\(on.map { $0.id + $0.name } ?? "")|\(p.words.text)|\(p.caught.map { "\($0.id) \($0.box)" } ?? "")|\(tell)|\(p.paused)|\(p.page)\(p.shift)\(p.select)\(p.capitals)|\(p.words.before.count)|\(lesson.map { "\($0.step)\($0.paused)\($0.moved)\($0.wrong)" } ?? "")"; if now != was { was = now; needsDisplay = true }
        // the eye at the right edge
        if dial == nil, p.dial.size.width > 0 { let d = DialLayer(p.dial, k: k); layer?.insertSublayer(d, at: 0); dial = d }; dial?.isHidden = p.mode != .point; if p.mode == .point { dial?.show(p, hot: on, gaze: pointer ?? at, lid: eyesShut) }
        extras(p, at); let gone = at.x <= -50 || lost || (p.mode == .point && on != nil && on?.id != "eye") || pointer != nil; CATransaction.begin(); CATransaction.setDisableActions(true); for l in [halo, ring, fill, dot] { l.isHidden = gone }; CATransaction.commit(); guard !gone else { held = nil; return }
        // the crosshair: free over empty places; over a button that has caught it, it opens out and becomes the button's edge
        let c = CGPoint(x: at.x * k, y: at.y * k), pull = p.pulledTo, box = pull.map { p.mode == .point ? px($0).insetBy(dx: -6, dy: -6) : px($0).insetBy(dx: 4, dy: 4) } ?? CGRect(x: c.x - 24, y: c.y - 24, width: 48, height: 48), r = min(pull == nil ? 24 : p.mode == .point ? 12 : 22, box.width / 2, box.height / 2), path = CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil)
        let id: Int?? = .some(pull.map { Int($0.midX * 97 + $0.midY * 8191) }), new = held.map { $0 != id! } ?? true, first = held == nil; held = id
        for l in [halo, ring, fill] { let from = l.presentation()?.path ?? l.path; l.path = path; guard !first, let from else { continue }; if new { let a = CASpringAnimation(keyPath: "path"); a.fromValue = from; a.toValue = path; a.damping = 17; a.stiffness = 420; a.mass = 0.8; a.duration = min(0.45, a.settlingDuration); l.add(a, forKey: "path") } else if pull == nil { let a = CABasicAnimation(keyPath: "path"); a.fromValue = from; a.toValue = path; a.duration = 0.11; a.timingFunction = CAMediaTimingFunction(name: .easeOut); l.add(a, forKey: "path") } }
        CATransaction.begin(); CATransaction.setAnimationDuration(first ? 0 : 0.11); let share = p.share, counts = share > 0.12 && (p.mode != .point || p.restPresses); fill.strokeEnd = counts ? (share - 0.12) / 0.88 : 0; fill.opacity = counts ? 1 : 0; dot.position = c; dot.opacity = pull == nil ? 1 : 0; CATransaction.commit()
    }
    /// What the crosshair adds to say more: a dotted line to the button that pulls, an arrow for the head, a second edge on serious buttons, dots where the eyes were lost, a lid that falls with yours.
    private func extras(_ p: Pilot, _ at: Spot) {
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }; near.isHidden = true; edge.isHidden = true; arrow.isHidden = true; guard pointer == nil, p.mode == .point || p.mode == .type, !p.paused else { return }
        if lost { if last.x > -50 { near.path = CGPath(ellipseIn: CGRect(x: last.x * k - 24, y: last.y * k - 24, width: 48, height: 48), transform: nil); near.isHidden = false }; return }; guard at.x > -50 else { return }; last = at; let c = CGPoint(x: at.x * k, y: at.y * k)
        if p.mode == .point, let t = p.caught { let b = px(t.box).insetBy(dx: -6, dy: -6); if Pilot.serious(t.name) { let e = b.insetBy(dx: -9, dy: -9); edge.path = CGPath(roundedRect: e, cornerWidth: min(20, e.height / 2), cornerHeight: min(20, e.height / 2), transform: nil); edge.isHidden = false }
            if eyesShut > 0.5 { let l = CGMutablePath(), y = b.midY; l.move(to: CGPoint(x: b.minX, y: y)); l.addQuadCurve(to: CGPoint(x: b.maxX, y: y), control: CGPoint(x: b.midX, y: y + 10)); for (x, dx) in [(0.2, -5.0), (0.5, 0), (0.8, 5)] { let q = b.minX + b.width * x; l.move(to: CGPoint(x: q, y: y + 7)); l.addLine(to: CGPoint(x: q + dx, y: y + 17)) }; arrow.path = l; arrow.isHidden = false; return } }
        else if p.mode == .point, !p.dialOpen, let t = p.nearest(at) { let b = px(t.box), q = CGPoint(x: min(max(c.x, b.minX), b.maxX), y: min(max(c.y, b.minY), b.maxY)), d = hypot(q.x - c.x, q.y - c.y); if d > 40 { let l = CGMutablePath(); l.move(to: CGPoint(x: c.x + (q.x - c.x) * 30 / d, y: c.y + (q.y - c.y) * 30 / d)); l.addLine(to: q); near.path = l; near.isHidden = false } }
        if p.steer.on { let v = CGVector(dx: at.x - turned.x, dy: at.y - turned.y); turned = Spot(turned.x + v.dx * 0.12, turned.y + v.dy * 0.12); let d = hypot(v.dx, v.dy); guard d > 0.12 else { return }; let b = p.pulledTo.map { px($0) } ?? CGRect(x: c.x - 24, y: c.y - 24, width: 48, height: 48), u = CGVector(dx: v.dx / d, dy: v.dy / d), side = abs(u.dx) * b.width / 2 + abs(u.dy) * b.height / 2 + 24, m = CGPoint(x: b.midX + u.dx * side, y: b.midY + u.dy * side), l = CGMutablePath()
            for i in 0..<2 { let o = CGPoint(x: m.x + u.dx * Double(i) * 13, y: m.y + u.dy * Double(i) * 13); l.move(to: CGPoint(x: o.x - u.dx * 9 - u.dy * 10, y: o.y - u.dy * 9 + u.dx * 10)); l.addLine(to: o); l.addLine(to: CGPoint(x: o.x - u.dx * 9 + u.dy * 10, y: o.y - u.dy * 9 - u.dx * 10)) }; arrow.path = l; arrow.isHidden = false } else { turned = at }
    }
    /// A ring that runs outwards from the button that was just pressed.
    func pulse(_ box: CGRect) { guard let host = layer, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }; let r = px(box).insetBy(dx: -6, dy: -6), l = CAShapeLayer(), big = r.insetBy(dx: -34, dy: -34); l.fillColor = nil; l.strokeColor = Ink.coral.cgColor; l.opacity = 0; host.addSublayer(l)
        let a = CABasicAnimation(keyPath: "path"); a.fromValue = CGPath(roundedRect: r, cornerWidth: min(12, r.height / 2), cornerHeight: min(12, r.height / 2), transform: nil); a.toValue = CGPath(roundedRect: big, cornerWidth: 40, cornerHeight: 40, transform: nil); let b = CABasicAnimation(keyPath: "opacity"); b.fromValue = 1; b.toValue = 0; let w = CABasicAnimation(keyPath: "lineWidth"); w.fromValue = 10; w.toValue = 1
        let g = CAAnimationGroup(); g.animations = [a, b, w]; g.duration = 0.5; g.timingFunction = CAMediaTimingFunction(name: .easeOut); CATransaction.begin(); CATransaction.setCompletionBlock { l.removeFromSuperlayer() }; l.add(g, forKey: nil); CATransaction.commit() }

    private func shape(_ r: CGRect, _ q: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: q, yRadius: q) }
    /// A key with some height to it. The one you look at goes down and turns coral.
    private func key(_ r: CGRect, _ face: NSColor, _ side: NSColor, _ on: Bool, _ q: CGFloat = 14) { let h: CGFloat = 7; (on ? Ink.rust : side).setFill(); shape(CGRect(x: r.minX, y: r.minY + h, width: r.width, height: r.height - h), q).fill(); (on ? Ink.coral : face).setFill(); shape(CGRect(x: r.minX, y: r.minY + (on ? h - 2 : 0), width: r.width, height: r.height - h), q).fill() }
    static func sign(_ n: String, _ c: CGPoint, _ size: CGFloat, _ color: NSColor) { guard let i = NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .bold).applying(n == "face.smiling" ? .init(hierarchicalColor: color) : .init(paletteColors: [color]))) else { return }; i.draw(in: CGRect(x: c.x - i.size.width / 2, y: c.y - i.size.height / 2, width: i.size.width, height: i.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
    static let signs = ["mac": "command", "more": "square.grid.2x2.fill", "shift": "shift", "lock": "capslock", "return": "return", "select": "selection.pin.in.out", "go:-2": "arrow.left.to.line", "go:-1": "arrow.left", "go:1": "arrow.right", "go:2": "arrow.right.to.line", "page:letters": "textformat.abc", "page:numbers": "textformat.123", "page:whole": "keyboard", "page:smileys": "face.smiling", "page:mac": "command", "mac:esc": "escape", "mac:tab": "arrow.right.to.line", "mac:undo": "arrow.uturn.backward", "mac:redo": "arrow.uturn.forward", "mac:all": "checklist", "mac:cut": "scissors", "mac:copy": "doc.on.doc", "mac:paste": "doc.on.clipboard", "mac:save": "square.and.arrow.down", "mac:find": "magnifyingglass", "mac:pageup": "arrow.up.doc", "mac:pagedown": "arrow.down.doc", "mac:home": "arrow.left.to.line", "mac:end": "arrow.right.to.line", "mac:up": "arrow.up", "mac:down": "arrow.down", "mac:left": "arrow.left", "mac:right": "arrow.right", "mac:space": "space", "mac:return": "return", "mac:delete": "delete.left", "type": "keyboard.fill", "up": "chevron.up", "down": "chevron.down", "pause": "pause.fill", "insert": "text.insert", "speak": "speaker.wave.2.fill", "keep": "keyboard.fill", "clear": "arrow.counterclockwise", "leave": "xmark", "yes": "checkmark", "back": "arrow.uturn.backward", "delete": "delete.left", "done": "checkmark"]
    override func draw(_ dirty: NSRect) {
        guard let p = pilot else { return }; let inside = p.button(at: pointer ?? here); if let l = lesson, p.mode == .point || p.mode == .type { l.draw(bounds, k: k, caught: p.caught?.id) }
        switch p.mode {
        case .point:
            if let n = p.caught { let r = px(n.box).insetBy(dx: -6, dy: -6); Ink.coral.withAlphaComponent(0.20).setFill(); shape(r, min(12, r.height / 2)).fill(); tag(n.name, r) }
        case .cards, .sure, .finish, .pages:
            Ink.desk.setFill(); bounds.fill(); var ask = p.mode == .pages ? "Which keys?" : "Which one?"; if case .sure = p.mode { ask = "This one matters. Are you sure?" }; if p.mode == .finish { ask = p.words.text.isEmpty ? "What now?" : sentence(p.words.text) }; write(ask, in: CGRect(x: 40, y: 10, width: bounds.width - 80, height: 1.7 * k), size: 44, weight: 750, lines: 1)
            for z in p.zones { let on = z.id == inside?.id, r = px(z.box), s = Self.signs[z.id]; key(r, .white, Ink.line, on, 26); if let s { Self.sign(s, CGPoint(x: r.midX, y: r.midY - 34), 50, on ? Ink.ink : z.id == "yes" ? Ink.red : Ink.ink) }; write(z.name, in: s == nil ? r.insetBy(dx: 24, dy: 24) : CGRect(x: r.minX + 20, y: r.midY + 6, width: r.width - 40, height: r.height / 2 - 24), size: 36, weight: 700, lines: s == nil ? 3 : 2) }
        case .type: board(p, inside)
        }
        if !tell.isEmpty, p.mode != .type || p.page == .mac { let w = min(bounds.width - 40, NSAttributedString(string: tell, attributes: [.font: Face.ns(22, 650)]).size().width + 64), r = CGRect(x: bounds.midX - w / 2, y: p.mode != .type ? bounds.height - 92 : (p.zones.first?.box.minY ?? 3) * k - 84, width: w, height: 56); Ink.night.withAlphaComponent(0.96).setFill(); shape(r, 28).fill(); write(tell, in: r.insetBy(dx: 20, dy: 6), size: 22, color: Ink.paper, lines: 1) }
    }
    /// The keyboard. Mac keys leave the app above in view, because they work on it at once.
    private func board(_ p: Pilot, _ inside: Pilot.Zone?) {
        let mac = p.page == .mac, whole = p.page == .whole, up = p.capitals
        if mac { let y = (p.zones.first?.box.minY ?? 0) * k; Ink.desk.setFill(); CGRect(x: 0, y: y - 10, width: bounds.width, height: bounds.height - y + 10).fill() } else { Ink.desk.setFill(); bounds.fill()
            let a = p.words.before, b = p.words.after, all = sentence(a + b), cut = all.index(all.startIndex, offsetBy: min(a.count, all.count)), head = String(all[..<cut]), more = p.zones.last { $0.id == "more" }.map { px($0.box).minX } ?? bounds.width, area = CGRect(x: 30, y: 6, width: more - 60, height: (p.zones.first?.box.minY ?? 2) * k - 12 - (tell.isEmpty ? 0 : 34)); if !tell.isEmpty { write(tell, in: CGRect(x: 30, y: area.maxY - 2, width: area.width, height: 32), size: 21, weight: 650, color: Ink.rust, lines: 1, left: true) }
            if all.isEmpty { write(p.page.exact ? "Look at a key. Turn your head a little to reach it exactly." : "Look at the letters. Near is close enough.", in: area, size: whole ? 34 : 42, weight: 450, color: Ink.soft, lines: 1, left: true) }
            else { let shown = (head.count > 90 ? "…" + head.suffix(88) : head).replacingOccurrences(of: "\n", with: "⏎ ") + "|" + String(all[cut...].prefix(30)); write(shown, in: area, size: whole ? 40 : 50, weight: 750, lines: shown.count > 44 ? 2 : 1, left: true) } }
        let own = p.words.fixed?.from
        for z in p.zones where !z.name.isEmpty { let gap: CGFloat = whole ? 4 : 5, r = px(z.box).insetBy(dx: gap, dy: gap), on = z.id == inside?.id && z.name == inside?.name, char = (z.letter != nil && z.letter != 27) || z.id == "put", word = z.id.hasPrefix("word"), lit = (z.id == "shift" && p.shift > 0) || (z.id == "lock" && p.shift == 2) || (z.id == "select" && p.select)
            key(r, word || lit ? Ink.ink : char || z.letter == 27 ? .white : Ink.mint, word || lit ? Ink.c(0x06191d) : Ink.line, on, whole ? 11 : 14); let face = CGRect(x: r.minX + 6, y: r.minY + (on ? 5 : 0), width: r.width - 12, height: r.height - 7), tint = (word || lit) && !on ? Ink.paper : Ink.ink
            if z.letter == 27 { Ink.line.setFill(); shape(CGRect(x: face.midX - 60, y: face.midY - 3, width: 120, height: 6), 3).fill(); continue }
            if char { write(up && z.letter != nil ? z.name.uppercased() : z.name, in: face, size: whole ? 36 : 46, weight: 700, color: tint, lines: 1); continue }
            if word { let name = z.name == "i" || z.name.hasPrefix("i'") ? "I" + z.name.dropFirst() : up && p.words.before.last?.isLetter != true ? z.name.prefix(1).uppercased() + z.name.dropFirst() : z.name; write(z.name == own || !p.words.known(z.name) ? "“\(z.name)”" : name, in: face, size: 34, color: tint, lines: 1); continue }
            var s = Self.signs[z.id]; if z.id == "shift" { s = ["shift", "shift.fill", "capslock.fill"][p.shift] }; if z.id == "page:letters" || z.id == "page:numbers" { s = nil }
            guard let s else { write(z.name, in: face, size: 30, color: tint, lines: 2); continue }; let low = r.height < 90, name = CGRect(x: face.minX, y: face.midY + (low ? 4 : 6), width: face.width, height: 34)
            if z.id.hasPrefix("go:") { Self.sign(s, CGPoint(x: face.midX, y: face.midY), 24, tint) } else { Self.sign(s, CGPoint(x: face.midX, y: face.midY - 18), low ? 22 : 27, tint); write(z.name, in: name, size: 21, weight: 650, color: tint, lines: 1) } }
    }
    /// The name of the caught button in large letters, so the person knows what a blink will press.
    private func tag(_ name: String, _ r: CGRect) { let w = min(380, NSAttributedString(string: name, attributes: [.font: Face.ns(22, 700)]).size().width + 40), x = min(max(r.midX - w / 2, 8), bounds.width - w - 8), y = r.minY > 72 ? r.minY - 56 : r.maxY + 12, b = CGRect(x: x, y: y, width: w, height: 44); Ink.night.withAlphaComponent(0.96).setFill(); shape(b, 14).fill(); write(name, in: b.insetBy(dx: 14, dy: 4), size: 22, weight: 700, color: Ink.paper, lines: 1) }
}

