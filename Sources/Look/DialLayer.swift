import AppKit
import GazeCore

/// The eye at the right edge. Small and half hidden at rest; it opens into a dial when you look at it, and its lids close while paused. All layers, so the graphics chip does the moving.
final class DialLayer: CALayer {
    let look: Dial, k: Double; private let turn = CALayer(), far = CAShapeLayer(), near = CAShapeLayer(), rim = CAShapeLayer(), pupil = CAShapeLayer(), glint = CAShapeLayer(), upper = CAShapeLayer(), lower = CAShapeLayer(), lashes = CAShapeLayer(), labels = CALayer(), eye = CALayer(); private var pieces: [CAShapeLayer] = [], was = "", size = 0.0
    private var r: Double { look.r * k }; private var c: CGPoint { CGPoint(x: r, y: r) }
    init(_ d: Dial, k: Double) { look = d; self.k = k; super.init(); isGeometryFlipped = false; bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2); position = CGPoint(x: d.c.x * k, y: d.c.y * k); eye.frame = bounds; eye.cornerRadius = r; eye.masksToBounds = true; eye.backgroundColor = Ink.c(0x061f25).cgColor; addSublayer(eye)
        func line(_ l: CAShapeLayer, _ color: NSColor, _ w: Double) { l.frame = bounds; l.fillColor = nil; l.strokeColor = color.cgColor; l.lineWidth = w; l.lineCap = .round; eye.addSublayer(l) }
        line(far, Ink.c(0x5fc3b7), 3); line(near, Ink.coral, 4); for _ in 0..<4 { let p = CAShapeLayer(); p.frame = bounds; p.lineWidth = 12; p.lineJoin = .round; eye.addSublayer(p); pieces.append(p) }
        for l in [pupil, glint, upper, lower] { l.frame = bounds; eye.addSublayer(l) }; pupil.path = ring(look.pupil * k); glint.fillColor = Ink.paper.withAlphaComponent(0.92).cgColor; upper.fillColor = Ink.coral.cgColor; lower.fillColor = Ink.c(0xe8532f).cgColor
        let lid = CGMutablePath(); lid.move(to: CGPoint(x: 0, y: -r)); lid.addLine(to: CGPoint(x: 2 * r, y: -r)); lid.addLine(to: CGPoint(x: 2 * r, y: r)); lid.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: r, y: r * 1.3)); lid.closeSubpath(); upper.path = lid
        let low = CGMutablePath(); low.move(to: CGPoint(x: 0, y: 3 * r)); low.addLine(to: CGPoint(x: 2 * r, y: 3 * r)); low.addLine(to: CGPoint(x: 2 * r, y: r)); low.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: r, y: r * 1.3)); low.closeSubpath(); lower.path = low
        line(lashes, Ink.ink, r * 0.036); let a = CGMutablePath(); a.move(to: CGPoint(x: 0, y: r)); a.addQuadCurve(to: CGPoint(x: 2 * r, y: r), control: CGPoint(x: r, y: r * 1.3)); for (x, y, u, v) in [(0.2, 1.054, -0.06, 0.155), (0.44, 1.103, -0.045, 0.17), (0.7, 1.137, -0.022, 0.175), (0.96, 1.15, 0, 0.175)] { a.move(to: CGPoint(x: r * x, y: r * y)); a.addLine(to: CGPoint(x: r * (x + u), y: r * (y + v))) }; lashes.path = a
        rim.frame = bounds; rim.fillColor = nil; rim.strokeColor = Ink.paper.withAlphaComponent(0.4).cgColor; addSublayer(rim); labels.frame = bounds; labels.contentsScale = 2; addSublayer(labels); set(shape: 0, 0); size = look.small / look.r; transform = CATransform3DMakeScale(size, size, 1) }
    override init(layer: Any) { let o = layer as! DialLayer; look = o.look; k = o.k; super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }
    private func ring(_ q: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: r - q, y: r - q, width: q * 2, height: q * 2), transform: nil) }
    private func at(_ q: Double, _ a: Double) -> CGPoint { CGPoint(x: r + q * cos(a), y: r + q * sin(a)) }
    /// Lids: 0 open, 1 shut.
    private func set(shape lid: Double, _ time: Double) { CATransaction.begin(); CATransaction.setAnimationDuration(time); CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut)); upper.transform = CATransform3DMakeTranslation(0, -(1 - lid) * r * 1.5, 0); for l in [lower, lashes] { l.transform = CATransform3DMakeTranslation(0, (1 - lid) * r * 1.2, 0) }; CATransaction.commit() }
    private func piece(_ s: Slice, _ on: Bool) -> CGPath { let p = CGMutablePath(), a0 = s.r0 * k + 6, a1 = s.r1 * k - 6 + (on ? 11 : 0), g0 = 11 / a0, g1 = 11 / a1; p.move(to: at(a0, s.from + g0)); p.addLine(to: at(a1, s.from + g1)); p.addArc(center: c, radius: a1, startAngle: s.from + g1, endAngle: s.to - g1, clockwise: false); p.addLine(to: at(a0, s.to - g0)); p.addArc(center: c, radius: a0, startAngle: s.to - g0, endAngle: s.from + g0, clockwise: true); p.closeSubpath(); return p }

    /// `hot` is the button under the gaze, `gaze` where the eyes are, `lid` how far the person's own eyes are shut.
    func show(_ p: Pilot, hot: Pilot.Zone?, gaze: Spot, lid: Double) {
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, open = p.dialOpen, want = (p.paused ? look.shut : open ? look.r : look.small) / look.r, now = "\(open) \(p.paused) \(hot?.id ?? "") \(lid > 0.5)"
        if want != size { let from = presentation()?.transform ?? transform; size = want; CATransaction.begin(); CATransaction.setDisableActions(true); transform = CATransform3DMakeScale(want, want, 1); CATransaction.commit(); if !still { let a = CASpringAnimation(keyPath: "transform"); a.fromValue = from; a.toValue = transform; a.damping = 20; a.stiffness = 300; a.mass = 0.9; a.duration = min(0.5, a.settlingDuration); add(a, forKey: "size") } }
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        // the threads of the iris reach towards the place you look at
        let to = atan2(gaze.y - look.c.y, gaze.x - look.c.x), a = CGMutablePath(), b = CGMutablePath()
        if open { for i in 0..<150 { let t = Double(i) / 150 * 2 * .pi; guard cos(t) < 0.12 else { continue }; let d = atan2(sin(t - to), cos(t - to)), w = gaze.x < -50 ? 0 : exp(-pow(d / 0.3, 2)), s = w > 0.35 ? b : a; s.move(to: at(r * 0.88, t)); s.addLine(to: at(r * (0.912 + Double(i % 3) * 0.0125 + 0.042 * w), t)) } }
        else { for i in 0..<44 { let t = Double(i) / 44 * 2 * .pi; a.move(to: at(r * 0.51, t)); a.addLine(to: at(r * (0.8 + Double(i % 3) * 0.035), t)) } }; far.path = a; near.path = b
        guard now != was else { return }; let blink = was.isEmpty ? 0 : 0.2; was = now; far.lineWidth = open ? 3 : 13; rim.lineWidth = open ? 2 : p.paused ? 0 : 8; rim.path = ring(r - (open ? 1 : 4)); let on = hot?.id == "pause" && !p.paused; pupil.fillColor = on ? Ink.coral.cgColor : Ink.c(0x020d10).cgColor; let q = open ? r * 0.032 : r * 0.085; glint.path = CGPath(ellipseIn: CGRect(x: r - r * (open ? 0.07 : 0.2) - q, y: r - r * (open ? 0.22 : 0.19) - q, width: q * 2, height: q * 2), transform: nil)
        for (l, z) in zip(pieces, p.zones.filter { $0.slice?.r0 ?? 0 > 0 }) { let h = z.id == hot?.id; l.isHidden = false; l.path = piece(z.slice!, h); l.fillColor = h ? Ink.coral.cgColor : Ink.c(0x184b54).cgColor; l.strokeColor = l.fillColor }; if !open { pieces.forEach { $0.isHidden = true } }
        set(shape: p.paused ? 1 : lid > 0.5 && !open ? 0.8 : 0, still ? 0 : blink); labels.contents = words(p, hot)
    }
    /// The signs and words on the dial, drawn once for each change.
    private func words(_ p: Pilot, _ hot: Pilot.Zone?) -> CGImage? {
        guard p.dialOpen || p.paused else { return nil }; let n = Int(r * 2), s = 2; guard let g = CGContext(data: nil, width: n * s, height: n * s, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.translateBy(x: 0, y: CGFloat(n * s)); g.scaleBy(x: CGFloat(s), y: -CGFloat(s)); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true); defer { NSGraphicsContext.restoreGraphicsState() }
        func put(_ sign: String, _ name: String, _ m: CGPoint, _ f: Double, _ color: NSColor) { OverlayView.sign(sign, CGPoint(x: m.x, y: m.y - 17 * f), 30 * f, color); write(name, in: CGRect(x: m.x - 66 * f, y: m.y + 8 * f, width: 132 * f, height: 30 * f), size: 20 * f, weight: 700, color: color, lines: 1) }
        if p.paused { put("play.fill", "Start", CGPoint(x: r * 0.42, y: r * 0.8), 1 / 0.42, Ink.ink); return g.makeImage() }
        for z in p.zones { let h = z.id == hot?.id; if z.id == "pause" { put("pause.fill", "Pause", at(look.pupil * k * 0.52, .pi), 1.05, h ? Ink.ink : Ink.paper) } else { put(OverlayView.signs[z.id] ?? "circle", z.name, at((z.slice!.r0 + z.slice!.r1) / 2 * k, (z.slice!.from + z.slice!.to) / 2), 1.05, h ? Ink.ink : Ink.paper) } }
        return g.makeImage() }
}
