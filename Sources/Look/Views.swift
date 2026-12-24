import AppKit
import GazeCore

enum Ink { static func c(_ h: Int, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
    static let ink = c(0x0d3138), paper = c(0xf7faf8), desk = c(0xdfe9e6), red = c(0xd9421f), line = c(0x9db7b4), soft = c(0x48666b) }
func write(_ s: String, in r: CGRect, size: CGFloat, weight: NSFont.Weight = .semibold, color: NSColor = Ink.ink, lines: Int = 2, left: Bool = false) {
    guard !s.isEmpty else { return }; let p = NSMutableParagraphStyle(); p.alignment = left ? .left : .center; p.lineBreakMode = .byWordWrapping; var f = size, t = NSAttributedString(), b = CGRect.zero
    repeat { t = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: f, weight: weight), .foregroundColor: color, .paragraphStyle: p]); b = t.boundingRect(with: CGSize(width: r.width, height: 9999), options: .usesLineFragmentOrigin); let widest = s.split(separator: " ").map { NSAttributedString(string: String($0), attributes: [.font: NSFont.systemFont(ofSize: f, weight: weight)]).size().width }.max() ?? 0; if b.height <= min(r.height, f * 1.3 * CGFloat(lines)) && widest <= r.width { break }; f -= 1 } while f > 11
    t.draw(with: CGRect(x: r.minX, y: r.midY - b.height / 2, width: r.width, height: b.height + 2), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
}
func sentence(_ t: String) -> String { var out = "", up = true; for w in t.split(separator: " ", omittingEmptySubsequences: false) { var s = String(w); if s == "i" || s.hasPrefix("i'") { s = "I" + s.dropFirst() }; if up, let f = s.first { s = f.uppercased() + s.dropFirst(); up = false }; if let l = s.last, ".?".contains(l) { up = true }; out += (out.isEmpty ? "" : " ") + s }; return out }

/// Everything drawn over the screen while the eyes are in control. The mouse passes through it, except on Look's own buttons.
final class OverlayView: NSView {
    var pilot: Pilot?, k = 50.0, lost = false, pointer: Spot?, onClick: ((Spot) -> Void)?; override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { let q = convert(e.locationInWindow, from: nil); onClick?(Spot(q.x / k, q.y / k)) }
    private func px(_ b: CGRect) -> CGRect { CGRect(x: b.minX * k, y: b.minY * k, width: b.width * k, height: b.height * k) }
    private func tile(_ r: CGRect, _ fill: NSColor, _ edge: NSColor? = Ink.line, _ w: CGFloat = 1.5) { let p = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10); fill.setFill(); p.fill(); if let edge { edge.setStroke(); p.lineWidth = w; p.stroke() } }
    override func draw(_ dirty: NSRect) {
        guard let p = pilot else { return }; let here = p.mode == .point && p.steer.on ? p.place : p.rest.place, eye = CGPoint(x: here.x * k, y: here.y * k), share = p.rest.share, inside = p.button(at: pointer ?? here)
        switch p.mode {
        case .point:
            for z in p.zones { let r = px(z.box).insetBy(dx: 5, dy: 5), on = z.id == inside?.id; tile(r, on ? Ink.ink : Ink.paper.withAlphaComponent(0.93)); write(z.name, in: r.insetBy(dx: 6, dy: 6), size: 19, color: on ? Ink.paper : Ink.ink) }
            if let n = p.caught { let r = px(n.box).insetBy(dx: -5, dy: -5), q = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8); Ink.red.withAlphaComponent(0.14).setFill(); q.fill(); Ink.paper.setStroke(); q.lineWidth = 7; q.stroke(); Ink.red.setStroke(); q.lineWidth = 3.5; q.stroke(); tag(n.name, r) }
        case .cards, .sure, .finish:
            Ink.desk.withAlphaComponent(0.97).setFill(); bounds.fill(); var ask = "Which one?"; if case .sure = p.mode { ask = "This one matters. Are you sure?" }; if p.mode == .finish { ask = p.words.text.isEmpty ? "What now?" : sentence(p.words.text) }; write(ask, in: CGRect(x: 0, y: 14, width: bounds.width, height: 1.3 * k), size: 34, weight: .bold)
            for z in p.zones { let on = z.id == inside?.id, r = px(z.box); tile(r, on ? Ink.ink : Ink.paper); write(z.name, in: r.insetBy(dx: 22, dy: 22), size: 34, color: on ? Ink.paper : Ink.ink, lines: 3) }
        case .type:
            Ink.desk.withAlphaComponent(0.98).setFill(); bounds.fill(); let t = sentence(p.words.text); write(t.isEmpty ? "Look at the letters. Near is close enough." : t + "|", in: CGRect(x: 26, y: 8, width: bounds.width - 52, height: size.height * 0.15 - 16), size: 40, weight: t.isEmpty ? .medium : .bold, color: t.isEmpty ? Ink.soft : Ink.ink, left: true)
            for z in p.zones where !z.name.isEmpty { let r = px(z.box).insetBy(dx: 4, dy: 4), on = z.id == inside?.id && z.name == inside?.name, plain = z.letter != nil && z.letter != 27; tile(r, on ? Ink.ink : z.letter != nil ? .white : z.id.hasPrefix("word") ? Ink.paper : Ink.desk, z.id.hasPrefix("word") ? Ink.ink : Ink.line); write(plain ? z.name.uppercased() : z.name, in: r.insetBy(dx: 8, dy: 6), size: plain ? 38 : 26, weight: plain ? .bold : .semibold, color: on ? Ink.paper : Ink.ink, lines: 1) }
        }
        var tell = p.note; if lost { tell = "I can't see your eyes" } else if p.paused { tell = "Paused. Look at Start to go on." }
        if !tell.isEmpty { let r = CGRect(x: bounds.midX - 210, y: bounds.height - 84, width: 420, height: 48); tile(r, Ink.ink, nil); write(tell, in: r.insetBy(dx: 12, dy: 6), size: 19, color: Ink.paper, lines: 1) }
        guard here.x > -50, !lost, pointer == nil else { shown = nil; return }
        // the crosshair: free over empty places, pulled to the middle of a button that has caught it
        let pull = p.pulledTo, to = pull.map { CGPoint(x: $0.midX * k, y: ($0.minY + $0.height * (p.mode == .point ? 0.5 : 0.78)) * k) } ?? eye, from = shown ?? to, quick = pull == nil ? 0.5 : 0.35, c = CGPoint(x: from.x + (to.x - from.x) * quick, y: from.y + (to.y - from.y) * quick), R: CGFloat = pull == nil ? 24 : 15; shown = c
        func cross(_ color: NSColor, _ w: CGFloat) { let q = NSBezierPath(ovalIn: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)); for (x, y) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] { q.move(to: CGPoint(x: c.x + x * R * 0.55, y: c.y + y * R * 0.55)); q.line(to: CGPoint(x: c.x + x * R * 1.5, y: c.y + y * R * 1.5)) }; color.setStroke(); q.lineWidth = w; q.stroke() }
        cross(Ink.paper.withAlphaComponent(0.9), 7); cross(pull == nil ? Ink.ink.withAlphaComponent(0.65) : Ink.red, 3)
        if share > 0.12, p.mode != .point || p.restPresses || inside != nil { let a = NSBezierPath(); a.appendArc(withCenter: c, radius: R, startAngle: -90, endAngle: -90 + 360 * (share - 0.12) / 0.88); Ink.red.setStroke(); a.lineWidth = 6; a.lineCapStyle = .round; a.stroke() }
    }
    private var shown: CGPoint?
    /// The name of the caught button in large letters, so the person knows what a blink will press.
    private func tag(_ name: String, _ r: CGRect) { let w = min(320, max(110, CGFloat(name.count) * 11 + 36)), x = min(max(r.midX - w / 2, 6), bounds.width - w - 6), y = r.minY > 60 ? r.minY - 44 : r.maxY + 10, b = CGRect(x: x, y: y, width: w, height: 34); tile(b, Ink.ink, nil); write(name, in: b.insetBy(dx: 12, dy: 4), size: 17, color: Ink.paper, lines: 1) }
    private var size: CGSize { bounds.size }
}

/// The dots to look at while the app learns your eyes, then a few new ones to measure how well it learned.
final class DotsView: NSView {
    var k = 50.0, spot: Spot?, shrink = 0.0, words = "", small = "", guess: Spot?; var onEscape: (() -> Void)?
    override var isFlipped: Bool { true }; override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { onEscape?() } }
    override func draw(_ dirty: NSRect) {
        Ink.desk.setFill(); bounds.fill(); write(words, in: CGRect(x: bounds.width * 0.15, y: bounds.height * 0.36, width: bounds.width * 0.7, height: 120), size: 38, weight: .bold); write(small, in: CGRect(x: bounds.width * 0.2, y: bounds.height * 0.36 + 120, width: bounds.width * 0.6, height: 90), size: 21, weight: .medium, color: Ink.soft, lines: 3)
        guard let s = spot else { return }; let c = CGPoint(x: s.x * k, y: s.y * k), r = 12 + 34 * (1 - shrink); Ink.ink.withAlphaComponent(0.22).setFill(); NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill(); Ink.red.setFill(); NSBezierPath(ovalIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)).fill(); Ink.paper.setFill(); NSBezierPath(ovalIn: CGRect(x: c.x - 2.5, y: c.y - 2.5, width: 5, height: 5)).fill()
    }
}
