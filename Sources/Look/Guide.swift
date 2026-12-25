import AppKit
import GazeCore

/// The screens that teach: first the app learns your eyes, then you learn the app. Kept light on purpose, because a light screen lights your face.
enum Draw {
    static func disc(_ c: CGPoint, _ r: Double, _ f: NSColor) { f.setFill(); NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill() }
    static func line(_ p: [CGPoint], _ w: Double, _ color: NSColor, dash: Bool = false) { guard let f = p.first else { return }; let b = NSBezierPath(); b.move(to: f); p.dropFirst().forEach(b.line); b.lineWidth = w; b.lineCapStyle = .round; b.lineJoinStyle = .round; if dash { b.setLineDash([0.1, w * 3.2], count: 2, phase: 0) }; color.setStroke(); b.stroke() }
    /// One of Look's eyes. `look` runs from -1 to 1 each way, `lid` from 0 open to 1 shut.
    static func eye(_ c: CGPoint, _ r: Double, look: CGPoint, lid: Double) {
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }; disc(c, r, .white); NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).addClip()
        let i = CGPoint(x: c.x + look.x * r * 0.42, y: c.y + look.y * r * 0.42); disc(i, r * 0.56, Ink.c(0x061f25)); for n in 0..<30 { let a = Double(n) / 30 * 2 * .pi; line([CGPoint(x: i.x + cos(a) * r * 0.31, y: i.y + sin(a) * r * 0.31), CGPoint(x: i.x + cos(a) * r * (0.44 + Double(n % 3) * 0.025), y: i.y + sin(a) * r * (0.44 + Double(n % 3) * 0.025))], r * 0.035, Ink.c(0x5fc3b7)) }
        disc(i, r * 0.24, Ink.c(0x020d10)); disc(CGPoint(x: i.x - r * 0.13, y: i.y - r * 0.15), r * 0.085, .white); guard lid > 0.02 else { return }
        for (way, color) in [(-1.0, Ink.coral), (1.0, Ink.c(0xe8532f))] { let y = c.y + r * 0.1 + way * r * 1.25 * (1 - lid), b = NSBezierPath(), far = c.y + way * r * 2; b.move(to: CGPoint(x: c.x - r, y: far)); b.line(to: CGPoint(x: c.x - r, y: y)); b.curve(to: CGPoint(x: c.x + r, y: y), controlPoint1: CGPoint(x: c.x - r * 0.4, y: y + r * 0.3), controlPoint2: CGPoint(x: c.x + r * 0.4, y: y + r * 0.3)); b.line(to: CGPoint(x: c.x + r, y: far)); b.close(); color.setFill(); b.fill() }
        if lid > 0.9 { let y = c.y + r * 0.1; let b = NSBezierPath(); b.move(to: CGPoint(x: c.x - r, y: y)); b.curve(to: CGPoint(x: c.x + r, y: y), controlPoint1: CGPoint(x: c.x - r * 0.4, y: y + r * 0.3), controlPoint2: CGPoint(x: c.x + r * 0.4, y: y + r * 0.3)); b.lineWidth = r * 0.07; Ink.ink.setStroke(); b.stroke(); for (x, dx, d) in [(-0.55, -0.08, 0.16), (-0.2, -0.03, 0.215), (0.2, 0.03, 0.215), (0.55, 0.08, 0.16)] { line([CGPoint(x: c.x + r * x, y: y + r * d), CGPoint(x: c.x + r * (x + dx), y: y + r * (d + 0.2))], r * 0.07, Ink.ink) } }
    }
    static func eyes(_ c: CGPoint, _ r: Double, to p: CGPoint, lid: Double = 0) { let d = max(1, hypot(p.x - c.x, p.y - c.y)), m = min(1, d / (r * 3)), l = CGPoint(x: (p.x - c.x) / d * m, y: (p.y - c.y) / d * m); for s in [-1.0, 1.0] { eye(CGPoint(x: c.x + s * r * 1.12, y: c.y), r, look: l, lid: lid) } }
}

/// What the camera sees of the person, for the first screen.
struct Seat { var seen = false, x = 0.0, y = 0.0, wide = 0.12
    var near: String { wide < 0.075 ? "Come a little closer" : wide > 0.19 ? "Move back a little" : "" }
    var middle: String { x > 7 ? "Move a little to your left" : x < -7 ? "Move a little to your right" : "" }
    var good: Bool { seen && near.isEmpty && middle.isEmpty }; var hint: String { !seen ? "I can't see your eyes yet" : near.isEmpty ? middle : near } }

final class DotsView: NSView {
    /// Which part is on: 0 finding the face, 1 dots, 2 the moving dot, 3 shut eyes, 4 the check, 5 the result.
    var k = 50.0, spot: Spot?, shrink = 0.0, words = "", small = "", part = 1, leg = 0, seat = Seat(), ready = 0.0, miss = 0.0; var onEscape: (() -> Void)?, onGo: (() -> Void)?
    private var tick: Timer?, from = CACurrentMediaTime(), still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || EyesView.still; private var now: Double { still ? 0.9 : CACurrentMediaTime() - from }
    override var isFlipped: Bool { true }; override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { onEscape?() } else if [49, 36].contains(e.keyCode) { onGo?() } }
    override func mouseDown(with e: NSEvent) { if part == 0, begin.contains(convert(e.locationInWindow, from: nil)) { onGo?() } }
    /// Moves the pictures on the screens between the dots. While a dot is up nothing else moves.
    override func viewDidMoveToWindow() { tick?.invalidate(); tick = window == nil || still ? nil : Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in if let self, self.spot == nil { self.needsDisplay = true } } }
    static let parts = [("Look at dots", "30 seconds"), ("Follow one", "a minute"), ("Close your eyes", "a moment"), ("Quick check", "15 seconds")]
    private var begin: CGRect { CGRect(x: bounds.width * 0.54, y: bounds.height * 0.8, width: bounds.width * 0.39, height: 72) }
    override func draw(_ dirty: NSRect) {
        Ink.desk.setFill(); bounds.fill(); if let s = spot { return dot(CGPoint(x: s.x * k, y: s.y * k)) }; if part == 0 { return first() }; if part == 5 { return result() }; guard !words.isEmpty else { return }
        let w = bounds.width, h = bounds.height; picture(CGRect(x: w * 0.3, y: h * 0.12, width: w * 0.4, height: h * 0.34)); write(words, in: CGRect(x: w * 0.08, y: h * 0.5, width: w * 0.84, height: 90), size: 62, weight: 750, lines: 1); write(small, in: CGRect(x: w * 0.2, y: h * 0.5 + 96, width: w * 0.6, height: 80), size: 27, weight: 450, color: Ink.soft, lines: 2); rail(y: h * 0.84)
    }
    /// The dot. A ring of lashes closes in on it, which pulls the eyes to its middle.
    private func dot(_ c: CGPoint) { let r = 15 + 34 * (1 - shrink); Draw.disc(c, r + 7, Ink.coral.withAlphaComponent(0.15)); for i in 0..<24 { let a = Double(i) / 24 * 2 * .pi, e = r + 5 + 13 * (1 - shrink) + Double(i % 2) * 4; Draw.line([CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r), CGPoint(x: c.x + cos(a) * e, y: c.y + sin(a) * e)], 2.6, Ink.ink) }; Draw.disc(c, 10, Ink.red); Draw.disc(c, 2.5, .white) }
    /// The four parts in a row: done, now, still to come.
    private func rail(y: Double) { let n: Double = 4, full: Double = Double(bounds.width), w: Double = full * 0.72, x0: Double = (full - w) / 2
        for (i, p) in Self.parts.enumerated() { let done = i + 1 < part, on = i + 1 == part, left: Double = x0 + w / n * Double(i) + 6, r = CGRect(x: left, y: y, width: w / n - 12, height: 10); (on ? Ink.coral : done ? Ink.ink : Ink.line).setFill(); NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5).fill(); write(done ? p.0 + "  ✓" : p.0, in: CGRect(x: r.minX, y: r.maxY + 8, width: r.width, height: 30), size: 20, weight: on ? 750 : 550, color: on || done ? Ink.ink : Ink.soft, lines: 1) }
        write("Esc stops", in: CGRect(x: x0, y: y + 66, width: w, height: 26), size: 18, weight: 450, color: Ink.soft, lines: 1) }
    /// Shows what to do, with Look's own eyes doing it.
    private func picture(_ r: CGRect) { let t = now, c = CGPoint(x: r.midX, y: r.midY)
        switch part {
        case 1: let at = [CGPoint(x: 0.04, y: 0.1), CGPoint(x: 0.96, y: 0.2), CGPoint(x: 0.9, y: 0.95), CGPoint(x: 0.08, y: 0.9)], i = Int(t / 1.1) % 4, q = CGPoint(x: r.minX + at[i].x * r.width, y: r.minY + at[i].y * r.height); for a in at { Draw.disc(CGPoint(x: r.minX + a.x * r.width, y: r.minY + a.y * r.height), 7, Ink.line) }; Draw.eyes(c, 74, to: q); Draw.disc(q, 22, Ink.coral.withAlphaComponent(0.2)); Draw.disc(q, 12, Ink.red)
        case 2 where leg == 0: let p = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]; Draw.line(p, 5, Ink.line, dash: true); let q = (t / 1.4).truncatingRemainder(dividingBy: 3), i = Int(q), f = q - Double(i), at = CGPoint(x: p[i].x + (p[i + 1].x - p[i].x) * f, y: p[i].y + (p[i + 1].y - p[i].y) * f); Draw.eyes(c, 74, to: at); Draw.disc(at, 12, Ink.red)
        case 2: let s = leg == 1 ? -1.0 : 1.0, f = 0.5 - 0.5 * cos(min(1, (t / 1.8).truncatingRemainder(dividingBy: 1.5)) * .pi), a = CGPoint(x: c.x - s * 60, y: c.y), b = CGPoint(x: c.x + s * 60, y: c.y), ra = 62.0, rb = leg == 1 ? 86.0 : 46.0, m = CGPoint(x: a.x + (b.x - a.x) * f, y: c.y); Draw.eyes(m, ra + (rb - ra) * f, to: CGPoint(x: m.x, y: m.y)); let e = CGPoint(x: c.x + s * r.width * 0.5, y: c.y); Draw.line([CGPoint(x: e.x - s * 60, y: e.y), e], 9, Ink.coral); Draw.line([CGPoint(x: e.x - s * 22, y: e.y - 22), e, CGPoint(x: e.x - s * 22, y: e.y + 22)], 9, Ink.coral)
        case 3: Draw.eyes(c, 84, to: c, lid: min(1, max(0, (t.truncatingRemainder(dividingBy: 4) - 0.4) / 0.3)))
        case 4: Draw.eyes(c, 74, to: CGPoint(x: c.x + cos(t * 1.7) * 300, y: c.y + sin(t * 1.7) * 200))
        default: break } }
    func restart() { from = CACurrentMediaTime() }

    // ---- the first screen ----
    private func first() {
        let w = bounds.width, h = bounds.height, frame = CGRect(x: w * 0.07, y: h * 0.13, width: w * 0.4, height: h * 0.74); Ink.night.setFill(); NSBezierPath(roundedRect: frame, xRadius: 34, yRadius: 34).fill()
        // your own eyes, where the camera sees them: they should land in the ring
        let c = CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.43), ideal = frame.width * 0.13, scale = ideal / 0.12, ok = seat.good; let ring = CGRect(x: c.x - ideal * 2.75, y: c.y - ideal * 1.75, width: ideal * 5.5, height: ideal * 3.5), b = NSBezierPath(roundedRect: ring, xRadius: ring.height / 2, yRadius: ring.height / 2); b.lineWidth = 5; b.lineCapStyle = .round; if !ok { b.setLineDash([0.1, 15], count: 2, phase: 0) }; (ok ? Ink.mint : Ink.c(0x5fc3b7)).setStroke(); b.stroke()
        if ready > 0 { let o = ring.insetBy(dx: -15, dy: -15), q = o.height / 2, flat = o.width - 2 * q, whole = 2 * flat + 2 * .pi * q, g = NSBezierPath(), m = Int(160 * min(1, ready)); for i in 0...m { var d = Double(i) / 160 * whole; let at: CGPoint
            // round the oval at an even pace, from the middle of its top edge
            if d < flat / 2 { at = CGPoint(x: o.midX + d, y: o.minY) } else { d -= flat / 2; if d < .pi * q { let a = d / q - .pi / 2; at = CGPoint(x: o.maxX - q + cos(a) * q, y: o.midY + sin(a) * q) } else { d -= .pi * q; if d < flat { at = CGPoint(x: o.maxX - q - d, y: o.maxY) } else { d -= flat; if d < .pi * q { let a = d / q + .pi / 2; at = CGPoint(x: o.minX + q + cos(a) * q, y: o.midY + sin(a) * q) } else { at = CGPoint(x: o.minX + q + d - .pi * q, y: o.minY) } } } }
            i == 0 ? g.move(to: at) : g.line(to: at) }; g.lineWidth = 8; g.lineCapStyle = .round; g.lineJoinStyle = .round; Ink.coral.setStroke(); g.stroke() }
        if seat.seen { let r = min(max(seat.wide * scale, ideal * 0.5), ideal * 1.6), m = CGPoint(x: min(max(c.x + seat.x / 7 * ideal * 1.1, frame.minX + r * 2.2), frame.maxX - r * 2.2), y: c.y); Draw.eyes(m, r, to: CGPoint(x: m.x, y: m.y)) } else { Draw.eyes(c, ideal, to: c, lid: 1) }
        write(ok ? "I can see you well" : seat.hint, in: CGRect(x: frame.minX + 24, y: frame.maxY - frame.height * 0.24, width: frame.width - 48, height: 80), size: 33, weight: 750, color: Ink.paper, lines: 2)
        write(ok ? "Hold it like this" : "The camera picture is never shown, saved or sent", in: CGRect(x: frame.minX + 24, y: frame.maxY - frame.height * 0.24 + 80, width: frame.width - 48, height: 30), size: 20, weight: 450, color: Ink.mint, lines: 1)
        let x = w * 0.54, wide = w * 0.39; write("First I learn your eyes", in: CGRect(x: x, y: h * 0.13, width: wide, height: 120), size: 54, weight: 750, lines: 2, left: true); write("About two minutes. Move only your eyes, unless I ask.", in: CGRect(x: x, y: h * 0.13 + 126, width: wide, height: 34), size: 23, weight: 450, color: Ink.soft, lines: 1, left: true)
        let y0 = h * 0.13 + 190, step = (h * 0.8 - 26 - y0) / 4
        for (i, p) in Self.parts.enumerated() { let q = CGPoint(x: x + 34, y: y0 + step * (Double(i) + 0.5)); Draw.disc(q, 34, .white); switch i { case 0: Draw.disc(q, 9, Ink.red); for j in 0..<12 { let a = Double(j) / 12 * 2 * .pi; Draw.line([CGPoint(x: q.x + cos(a) * 16, y: q.y + sin(a) * 16), CGPoint(x: q.x + cos(a) * 22, y: q.y + sin(a) * 22)], 2.4, Ink.ink) }; case 1: Draw.line([CGPoint(x: q.x - 19, y: q.y + 8), CGPoint(x: q.x - 6, y: q.y - 10), CGPoint(x: q.x + 4, y: q.y + 8), CGPoint(x: q.x + 13, y: q.y - 7)], 3.4, Ink.line, dash: true); Draw.disc(CGPoint(x: q.x + 16, y: q.y - 11), 7, Ink.red); case 2: Draw.eye(q, 22, look: .zero, lid: 1); default: OverlayView.sign("checkmark", q, 24, Ink.ink) }
            write(p.0, in: CGRect(x: x + 88, y: q.y - 22, width: wide * 0.52, height: 44), size: 28, weight: 700, lines: 1, left: true); write(p.1, in: CGRect(x: x + 88 + wide * 0.53, y: q.y - 20, width: wide * 0.47 - 88, height: 40), size: 21, weight: 450, color: Ink.soft, lines: 1, left: true) }
        let able = seat.seen; (able ? Ink.coral : Ink.line).setFill(); NSBezierPath(roundedRect: begin, xRadius: 14, yRadius: 14).fill(); write(ok ? "Starting by itself" : able ? "Start anyway" : "Waiting to see you", in: begin, size: 25, weight: 750, lines: 1); write("Click, press Space, or just hold still. Esc stops.", in: CGRect(x: begin.minX, y: begin.maxY + 10, width: begin.width, height: 28), size: 18, weight: 450, color: Ink.soft, lines: 1)
    }
    /// How close it is, drawn at its true size next to a real key.
    private func result() {
        let w = bounds.width, h = bounds.height, c = CGPoint(x: w * 0.27, y: h * 0.46), key = 2.86 * k; for (i, l) in ["r", "t", "y", "f", "g", "h", "v", "b", "n"].enumerated() { let r = CGRect(x: c.x - key * 1.5 + Double(i % 3) * key, y: c.y - key * 1.5 + Double(i / 3) * key, width: key, height: key).insetBy(dx: 5, dy: 5); Ink.line.setFill(); NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: 6), xRadius: 14, yRadius: 14).fill(); NSColor.white.setFill(); NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).fill(); write(l, in: r, size: 42, weight: 700, color: Ink.soft, lines: 1) }
        let r = miss * k; Draw.disc(c, r, Ink.coral.withAlphaComponent(0.28)); let o = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)); o.lineWidth = 5; Ink.coral.setStroke(); o.stroke(); write("Real size on your screen", in: CGRect(x: c.x - 200, y: c.y + key * 1.5 + 18, width: 400, height: 30), size: 20, weight: 450, color: Ink.soft, lines: 1)
        let x = w * 0.52, wide = w * 0.42; write("I know your eyes now", in: CGRect(x: x, y: h * 0.27, width: wide, height: 70), size: 56, weight: 750, lines: 1, left: true); write(String(format: "Usually I am off by %.1f cm. The orange ring shows how much that is.", miss), in: CGRect(x: x, y: h * 0.27 + 84, width: wide, height: 80), size: 27, weight: 450, lines: 2, left: true)
        write(miss < 2 ? "That is good. Letters work well, and a small turn of your head reaches the small buttons." : miss < 3.2 ? "Fine for the big keys. For small buttons, turn your head a little." : "That is far. Try again with more light on your face.", in: CGRect(x: x, y: h * 0.27 + 176, width: wide, height: 90), size: 24, weight: 450, color: Ink.soft, lines: 3, left: true); write(words, in: CGRect(x: x, y: h * 0.27 + 290, width: wide, height: 40), size: 24, weight: 700, color: Ink.rust, lines: 1, left: true) }
}

/// Four small tasks, on a page of Look's own where nothing real can be pressed.
final class Lesson {
    var step = 0, paused = false, moved = 0.0, wrong = "", since = CACurrentMediaTime(); let size: CGSize, rest: Bool, head: Bool; init(_ s: CGSize, rest: Bool, head: Bool) { size = s; self.rest = rest; self.head = head }
    static let count = 4; var over: Bool { step >= Self.count }
    var title: String { ["Press a big button", "Now a small one", "Open the eye", "Pause and wake up", "That is all"][step] }
    var how: String { wrong.isEmpty ? [rest ? "Look at Hello and keep looking until you hear a sound." : "Look at Hello until it has an orange edge. Then close your eyes until you hear a sound.",
        head ? "Press Open. If another one lights up, keep looking at Open and turn your head a little towards it." : "Press Open. If another one lights up, look a little past Open.",
        "Look at the eye on the right edge. It opens. Then rest your eyes on Scroll down.", paused ? "Asleep: nothing can be pressed now. Look at Start to wake it." : "Open the eye again and rest on its middle. It asks twice, so you never pause by accident.", "Esc stops Look at any time."][step] : wrong }
    var targets: [Target] { switch step { case 0: [Target(id: 1, name: "Hello", box: CGRect(x: size.width * 0.5 - 3.4, y: size.height * 0.52, width: 6.8, height: 2.6))]
        case 1: ["Save", "Open", "Print"].enumerated().map { Target(id: $0 + 1, name: $1, box: CGRect(x: size.width * 0.5 - 3.3 + Double($0) * 2.3, y: size.height * 0.56, width: 2, height: 0.8)) }; default: [] } }
    /// Nobody gets stuck here: somebody who can't use the hands has no Esc key to press.
    func late(_ t: Double) -> Bool { guard !over, t - since > 45 else { return false }; step += 1; paused = false; wrong = over ? "" : "Let us go on. You can come back to this."; since = t; return true }
    /// Returns true when the task is done.
    func did(_ a: Act) -> Bool { wrong = ""
        switch (step, a) { case (0, .press): break; case (1, .press(let t)): if t.name != "Open" { wrong = "That was \(t.name). Try Open once more."; return false }; case (2, .scroll(let d)): moved -= Double(d) * 60; if d > 0 { return false }; case (3, .paused(let p)): paused = p; if p { return false }; default: return false }
        step += 1; since = CACurrentMediaTime(); return true }
    func draw(_ b: CGRect, k: Double, caught: Int?) {
        Ink.desk.setFill(); b.fill(); for i in 0..<Self.count { let r = CGRect(x: b.midX - 200 + Double(i) * 100 + 6, y: b.height * 0.1, width: 88, height: 10); (i < step ? Ink.ink : i == step ? Ink.coral : Ink.line).setFill(); NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5).fill() }
        write(title, in: CGRect(x: b.width * 0.1, y: b.height * 0.14, width: b.width * 0.8, height: 84), size: 60, weight: 750, lines: 1); write(how, in: CGRect(x: b.width * 0.2, y: b.height * 0.14 + 92, width: b.width * 0.6, height: 84), size: 27, weight: 450, color: wrong.isEmpty ? Ink.soft : Ink.rust, lines: 2)
        for t in targets { let r = CGRect(x: t.box.minX * k, y: t.box.minY * k, width: t.box.width * k, height: t.box.height * k), h = 6.0, q = step == 0 ? 20.0 : 9.0; Ink.line.setFill(); NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: h), xRadius: q, yRadius: q).fill(); NSColor.white.setFill(); NSBezierPath(roundedRect: r, xRadius: q, yRadius: q).fill(); write(t.name, in: r.insetBy(dx: 6, dy: 2), size: step == 0 ? 44 : 21, weight: 700, lines: 1) }
        if step == 2 || step == 3 { let page = CGRect(x: b.width * 0.24, y: b.height * 0.42, width: b.width * 0.36, height: b.height * 0.5); NSGraphicsContext.saveGraphicsState(); let clip = NSBezierPath(roundedRect: page, xRadius: 18, yRadius: 18); NSColor.white.setFill(); clip.fill(); clip.addClip(); for i in 0..<30 { let y = page.minY + 34 + Double(i) * 34 - moved, w = page.width - 80 - Double((i * 37) % 120); (i % 6 == 0 ? Ink.soft : Ink.mint).setFill(); NSBezierPath(roundedRect: CGRect(x: page.minX + 40, y: y, width: i % 6 == 0 ? w * 0.5 : w, height: i % 6 == 0 ? 16 : 12), xRadius: 6, yRadius: 6).fill() }; NSGraphicsContext.restoreGraphicsState() }
        if over { Draw.eyes(CGPoint(x: b.midX, y: b.height * 0.6), 96, to: CGPoint(x: b.midX, y: b.height * 0.6)) }
    }
}
