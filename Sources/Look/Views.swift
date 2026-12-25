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
func sentence(_ t: String) -> String { var out = "", up = true; for w in t.split(separator: " ", omittingEmptySubsequences: false) { var s = String(w); if s == "i" || s.hasPrefix("i'") { s = "I" + s.dropFirst() }; if up, let f = s.first { s = f.uppercased() + s.dropFirst(); up = false }; if let l = s.last, ".?".contains(l) { up = true }; out += (out.isEmpty ? "" : " ") + s }; return out }

/// Everything drawn over the screen while the eyes are in control. The mouse passes through it, except on Look's own buttons.
/// Buttons are redrawn only when something about them changes; the crosshair is a layer that the graphics chip moves smoothly in between.
final class OverlayView: NSView {
    var pilot: Pilot?, k = 50.0, lost = false, pointer: Spot?, onClick: ((Spot) -> Void)?; override var isFlipped: Bool { true }
    let halo = CAShapeLayer(), ring = CAShapeLayer(), fill = CAShapeLayer(), dot = CAShapeLayer(); private var was = "", held: Int?? = nil
    override init(frame f: NSRect) { super.init(frame: f); wantsLayer = true
        for (l, c, w) in [(halo, Ink.paper, 8.0), (ring, Ink.coral, 4.0), (fill, Ink.red, 8.0)] { l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = w; l.lineCap = .round; l.isHidden = true; layer?.addSublayer(l) }
        fill.strokeEnd = 0; ring.shadowColor = Ink.ink.cgColor; ring.shadowOpacity = 0.35; ring.shadowRadius = 6; ring.shadowOffset = .zero; dot.path = CGPath(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8), transform: nil); dot.fillColor = Ink.coral.cgColor; dot.strokeColor = Ink.paper.cgColor; dot.lineWidth = 2; dot.isHidden = true; layer?.addSublayer(dot) }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { let q = convert(e.locationInWindow, from: nil); onClick?(Spot(q.x / k, q.y / k)) }
    private func px(_ b: CGRect) -> CGRect { CGRect(x: b.minX * k, y: b.minY * k, width: b.width * k, height: b.height * k) }
    private var here: Spot { guard let p = pilot else { return Spot(-99, -99) }; return p.mode == .point && p.steer.on ? p.place : p.rest.place }
    private var tell: String { guard let p = pilot else { return "" }; return lost ? "I can't see your eyes" : p.paused ? "Paused. Look at Start to go on." : p.note }

    /// Call this after every reading. It moves the crosshair and redraws the buttons if they changed.
    func refresh() {
        guard let p = pilot else { return }; let at = here, on = p.button(at: pointer ?? at)
        let now = "\(p.mode)|\(p.zones.map { $0.id + $0.name })|\(on.map { $0.id + $0.name } ?? "")|\(p.words.text)|\(p.caught.map { "\($0.id) \($0.box)" } ?? "")|\(tell)|\(p.paused)"; if now != was { was = now; needsDisplay = true }
        let gone = at.x <= -50 || lost || pointer != nil; CATransaction.begin(); CATransaction.setDisableActions(true); for l in [halo, ring, fill, dot] { l.isHidden = gone }; CATransaction.commit(); guard !gone else { held = nil; return }
        // the crosshair: free over empty places; over a button that has caught it, it opens out and becomes the button's edge
        let c = CGPoint(x: at.x * k, y: at.y * k), pull = p.pulledTo, box = pull.map { p.mode == .point ? px($0).insetBy(dx: -6, dy: -6) : px($0).insetBy(dx: 4, dy: 4) } ?? CGRect(x: c.x - 24, y: c.y - 24, width: 48, height: 48), r = min(pull == nil ? 24 : p.mode == .point ? 12 : 22, box.width / 2, box.height / 2), path = CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil)
        let id: Int?? = .some(pull.map { Int($0.midX * 97 + $0.midY * 8191) }), new = held.map { $0 != id! } ?? true, first = held == nil; held = id
        for l in [halo, ring, fill] { let from = l.presentation()?.path ?? l.path; l.path = path; guard !first, let from else { continue }; if new { let a = CASpringAnimation(keyPath: "path"); a.fromValue = from; a.toValue = path; a.damping = 17; a.stiffness = 420; a.mass = 0.8; a.duration = min(0.45, a.settlingDuration); l.add(a, forKey: "path") } else if pull == nil { let a = CABasicAnimation(keyPath: "path"); a.fromValue = from; a.toValue = path; a.duration = 0.11; a.timingFunction = CAMediaTimingFunction(name: .easeOut); l.add(a, forKey: "path") } }
        CATransaction.begin(); CATransaction.setAnimationDuration(first ? 0 : 0.11); let share = p.rest.share, counts = share > 0.12 && (p.mode != .point || p.restPresses || on != nil); fill.strokeEnd = counts ? (share - 0.12) / 0.88 : 0; fill.opacity = counts ? 1 : 0; dot.position = c; dot.opacity = pull == nil ? 1 : 0; CATransaction.commit()
    }
    /// A ring that runs outwards from the button that was just pressed.
    func pulse(_ box: CGRect) { guard let host = layer, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }; let r = px(box).insetBy(dx: -6, dy: -6), l = CAShapeLayer(), big = r.insetBy(dx: -34, dy: -34); l.fillColor = nil; l.strokeColor = Ink.coral.cgColor; l.opacity = 0; host.addSublayer(l)
        let a = CABasicAnimation(keyPath: "path"); a.fromValue = CGPath(roundedRect: r, cornerWidth: min(12, r.height / 2), cornerHeight: min(12, r.height / 2), transform: nil); a.toValue = CGPath(roundedRect: big, cornerWidth: 40, cornerHeight: 40, transform: nil); let b = CABasicAnimation(keyPath: "opacity"); b.fromValue = 1; b.toValue = 0; let w = CABasicAnimation(keyPath: "lineWidth"); w.fromValue = 10; w.toValue = 1
        let g = CAAnimationGroup(); g.animations = [a, b, w]; g.duration = 0.5; g.timingFunction = CAMediaTimingFunction(name: .easeOut); CATransaction.begin(); CATransaction.setCompletionBlock { l.removeFromSuperlayer() }; l.add(g, forKey: nil); CATransaction.commit() }

    private func shape(_ r: CGRect, _ q: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: q, yRadius: q) }
    /// A key with some height to it. The one you look at goes down and turns coral.
    private func key(_ r: CGRect, _ face: NSColor, _ side: NSColor, _ on: Bool, _ q: CGFloat = 14) { let h: CGFloat = 7; (on ? Ink.rust : side).setFill(); shape(CGRect(x: r.minX, y: r.minY + h, width: r.width, height: r.height - h), q).fill(); (on ? Ink.coral : face).setFill(); shape(CGRect(x: r.minX, y: r.minY + (on ? h - 2 : 0), width: r.width, height: r.height - h), q).fill() }
    private func sign(_ n: String, _ c: CGPoint, _ size: CGFloat, _ color: NSColor) { guard let i = NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .bold).applying(.init(paletteColors: [color]))) else { return }; i.draw(in: CGRect(x: c.x - i.size.width / 2, y: c.y - i.size.height / 2, width: i.size.width, height: i.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
    private static let signs = ["type": "keyboard.fill", "up": "chevron.up", "down": "chevron.down", "pause": "pause.fill", "insert": "text.insert", "speak": "speaker.wave.2.fill", "keep": "keyboard.fill", "clear": "arrow.counterclockwise", "leave": "xmark", "yes": "checkmark", "back": "arrow.uturn.backward", "delete": "delete.left", "done": "checkmark"]
    override func draw(_ dirty: NSRect) {
        guard let p = pilot else { return }; let inside = p.button(at: pointer ?? here)
        switch p.mode {
        case .point:
            if let a = p.zones.first, let z = p.zones.last { let all = px(a.box.union(z.box)).insetBy(dx: 6, dy: 0); Ink.night.withAlphaComponent(0.94).setFill(); shape(all, 24).fill(); Ink.paper.withAlphaComponent(0.22).setStroke(); let e = shape(all.insetBy(dx: 0.75, dy: 0.75), 23.5); e.lineWidth = 1.5; e.stroke() }
            for z in p.zones { let r = px(z.box).insetBy(dx: 13, dy: 6), on = z.id == inside?.id, ink = on ? Ink.ink : Ink.paper; if on { Ink.coral.setFill(); shape(r, 18).fill() }; sign(p.paused ? "play.fill" : Self.signs[z.id] ?? "circle", CGPoint(x: r.midX, y: r.midY - 14), 30, ink); write(z.name, in: CGRect(x: r.minX + 4, y: r.midY + 14, width: r.width - 8, height: 30), size: 19, color: ink, lines: 1) }
            if let n = p.caught { let r = px(n.box).insetBy(dx: -6, dy: -6); Ink.coral.withAlphaComponent(0.20).setFill(); shape(r, min(12, r.height / 2)).fill(); tag(n.name, r) }
        case .cards, .sure, .finish:
            Ink.desk.setFill(); bounds.fill(); var ask = "Which one?"; if case .sure = p.mode { ask = "This one matters. Are you sure?" }; if p.mode == .finish { ask = p.words.text.isEmpty ? "What now?" : sentence(p.words.text) }; write(ask, in: CGRect(x: 40, y: 10, width: bounds.width - 80, height: 1.7 * k), size: 44, weight: 750, lines: 1)
            for z in p.zones { let on = z.id == inside?.id, r = px(z.box), s = Self.signs[z.id]; key(r, .white, Ink.line, on, 26); if let s { sign(s, CGPoint(x: r.midX, y: r.midY - 34), 50, on ? Ink.ink : z.id == "yes" ? Ink.red : Ink.ink) }; write(z.name, in: s == nil ? r.insetBy(dx: 24, dy: 24) : CGRect(x: r.minX + 20, y: r.midY + 6, width: r.width - 40, height: r.height / 2 - 24), size: 36, weight: 700, lines: s == nil ? 3 : 2) }
        case .type:
            Ink.desk.setFill(); bounds.fill(); let t = sentence(p.words.text); write(t.isEmpty ? "Look at the letters. Near is close enough." : t + "|", in: CGRect(x: 30, y: 8, width: bounds.width - 60, height: bounds.height * 0.15 - 16), size: 50, weight: t.isEmpty ? 450 : 750, color: t.isEmpty ? Ink.soft : Ink.ink, left: true)
            for z in p.zones where !z.name.isEmpty { let r = px(z.box).insetBy(dx: 5, dy: 5), on = z.id == inside?.id && z.name == inside?.name, plain = z.letter != nil && z.letter != 27, word = z.id.hasPrefix("word"); key(r, word ? Ink.ink : z.letter != nil ? .white : Ink.mint, word ? Ink.c(0x06191d) : Ink.line, on)
                let face = CGRect(x: r.minX + 8, y: r.minY + (on ? 5 : 0), width: r.width - 16, height: r.height - 7), tint = word && !on ? Ink.paper : Ink.ink; if let s = Self.signs[z.id] { sign(s, CGPoint(x: face.midX - 52, y: face.midY), 24, tint); write(z.name, in: CGRect(x: face.midX - 26, y: face.minY, width: face.width / 2 + 20, height: face.height), size: 29, color: tint, lines: 1, left: true) } else if z.letter != 27 { write(plain ? z.name.uppercased() : z.name, in: face, size: plain ? 46 : 34, weight: plain ? 750 : 650, color: tint, lines: 1) } else { Ink.line.setFill(); shape(CGRect(x: face.midX - 60, y: face.midY - 3, width: 120, height: 6), 3).fill() } }
        }
        if !tell.isEmpty { let w = min(bounds.width - 40, NSAttributedString(string: tell, attributes: [.font: Face.ns(22, 650)]).size().width + 64), r = CGRect(x: bounds.midX - w / 2, y: bounds.height - 92, width: w, height: 56); Ink.night.withAlphaComponent(0.96).setFill(); shape(r, 28).fill(); write(tell, in: r.insetBy(dx: 20, dy: 6), size: 22, color: Ink.paper, lines: 1) }
    }
    /// The name of the caught button in large letters, so the person knows what a blink will press.
    private func tag(_ name: String, _ r: CGRect) { let w = min(380, NSAttributedString(string: name, attributes: [.font: Face.ns(22, 700)]).size().width + 40), x = min(max(r.midX - w / 2, 8), bounds.width - w - 8), y = r.minY > 72 ? r.minY - 56 : r.maxY + 12, b = CGRect(x: x, y: y, width: w, height: 44); Ink.night.withAlphaComponent(0.96).setFill(); shape(b, 14).fill(); write(name, in: b.insetBy(dx: 14, dy: 4), size: 22, weight: 700, color: Ink.paper, lines: 1) }
}

/// The dots to look at while the app learns your eyes, then a few new ones to measure how well it learned. Kept light on purpose: a light screen lights your face.
final class DotsView: NSView {
    var k = 50.0, spot: Spot?, shrink = 0.0, words = "", small = ""; var onEscape: (() -> Void)?
    override var isFlipped: Bool { true }; override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { onEscape?() } }
    override func draw(_ dirty: NSRect) {
        Ink.desk.setFill(); bounds.fill(); write(words, in: CGRect(x: bounds.width * 0.1, y: bounds.height * 0.34, width: bounds.width * 0.8, height: 150), size: 62, weight: 750); write(small, in: CGRect(x: bounds.width * 0.2, y: bounds.height * 0.34 + 150, width: bounds.width * 0.6, height: 100), size: 25, weight: 450, color: Ink.soft, lines: 3)
        guard let s = spot else { return }; let c = CGPoint(x: s.x * k, y: s.y * k); func disc(_ r: CGFloat, _ f: NSColor) { f.setFill(); NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill() }
        // the ring closes in on the dot, which pulls the eyes to its middle
        let r = 16 + 40 * (1 - shrink), q = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); Ink.coral.withAlphaComponent(0.16).setFill(); q.fill(); Ink.ink.setStroke(); q.lineWidth = 3; q.stroke(); disc(10, Ink.red); disc(2.5, .white)
    }
}
