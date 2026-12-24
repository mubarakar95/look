import AppKit
/// A drawn face whose eyes can be pointed anywhere, so the whole chain can be tested without a camera.
public func drawnFace(_ gx: CGFloat, _ gy: CGFloat, shift: CGPoint = .zero, tilt: CGFloat = 0, zoom: CGFloat = 1, light: CGFloat = 1, shut: Bool = false, turn: CGPoint = .zero, lids: CGFloat = 0) -> CGImage {
    let w = 1280, h = 720, c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
    func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ k: CGColor) { c.setFillColor(k); c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)) }
    c.setFillColor(col(0.75, 0.78, 0.8)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    c.setFillColor(col(0.2, 0.25, 0.35)); c.fill(CGRect(x: 420, y: 0, width: 440, height: 130)); c.setFillColor(col(0.7, 0.5, 0.4)); c.fill(CGRect(x: 580, y: 80, width: 120, height: 120))
    c.translateBy(x: 640 + shift.x, y: 360 + shift.y); c.rotate(by: tilt); c.scaleBy(x: zoom, y: zoom); c.translateBy(x: -640, y: -360)
    // a turned head: what sticks out of the face (nose, mouth) slides further than the eyes, the outline slides back
    let nx = 50 * turn.x, ny = 50 * turn.y, lx = 18 * turn.x, ly = 18 * turn.y; c.saveGState(); c.translateBy(x: -20 * turn.x, y: -20 * turn.y)
    oval(640, 400, 172, 230, col(0.15, 0.1, 0.08)); oval(640, 360, 145, 200, col(0.85, 0.65, 0.53))
    let g = CGGradient(colorsSpace: nil, colors: [col(0.95, 0.78, 0.66, 0.7), col(0.6, 0.4, 0.3, 0.45)] as CFArray, locations: [0, 1])!
    c.saveGState(); c.addEllipse(in: CGRect(x: 495, y: 160, width: 290, height: 400)); c.clip(); c.drawRadialGradient(g, startCenter: CGPoint(x: 620, y: 390), startRadius: 20, endCenter: CGPoint(x: 640, y: 360), endRadius: 220, options: []); c.restoreGState(); c.restoreGState()
    for s in [-1.0, 1.0] as [CGFloat] {
        let x = 640 + s * 62, y: CGFloat = 392, lid = gy * lids;       // the upper lid follows the eye up and down, the lower one a little
         oval(x, y + 4, 40, 24, col(0.7, 0.5, 0.4, 0.6))
        let p = CGMutablePath(); p.move(to: CGPoint(x: x - 30, y: y)); p.addQuadCurve(to: CGPoint(x: x + 30, y: y), control: CGPoint(x: x, y: y + 26 + lid * 2)); p.addQuadCurve(to: CGPoint(x: x - 30, y: y), control: CGPoint(x: x, y: y - 20 + lid * 0.6))
        c.saveGState(); c.addPath(p); c.clip(); c.setFillColor(col(0.96, 0.95, 0.94)); c.fill(CGRect(x: x - 40, y: y - 30, width: 80, height: 60)); oval(x + gx, y + 2 + gy, 12.5, 12.5, col(0.3, 0.18, 0.1)); oval(x + gx, y + 2 + gy, 6, 6, col(0.02, 0.02, 0.02)); oval(x + gx + 3, y + 6 + gy, 2, 2, col(1, 1, 1)); c.restoreGState()
        if shut { oval(x, y + 2, 34, 17, col(0.83, 0.63, 0.52)); c.setStrokeColor(col(0.2, 0.12, 0.1)); c.setLineWidth(4); c.move(to: CGPoint(x: x - 31, y: y - 1)); c.addQuadCurve(to: CGPoint(x: x + 31, y: y - 1), control: CGPoint(x: x, y: y - 14)); c.strokePath() } else { c.setStrokeColor(col(0.2, 0.12, 0.1)); c.setLineWidth(3); c.move(to: CGPoint(x: x - 31, y: y)); c.addQuadCurve(to: CGPoint(x: x + 31, y: y), control: CGPoint(x: x, y: y + 28 + lid * 2)); c.strokePath() }
        c.setLineWidth(9); c.setStrokeColor(col(0.2, 0.13, 0.1)); c.move(to: CGPoint(x: x - 38, y: y + 36)); c.addQuadCurve(to: CGPoint(x: x + 38, y: y + 36), control: CGPoint(x: x, y: y + 54)); c.strokePath()
    }
    c.setStrokeColor(col(0.6, 0.4, 0.32)); c.setLineWidth(4); c.move(to: CGPoint(x: 628, y: 390)); c.addQuadCurve(to: CGPoint(x: 622 + nx, y: 312 + ny), control: CGPoint(x: 624 + nx / 2, y: 345 + ny / 2)); c.addQuadCurve(to: CGPoint(x: 658 + nx, y: 312 + ny), control: CGPoint(x: 640 + nx, y: 298 + ny)); c.strokePath(); oval(630 + nx, 310 + ny, 5, 3, col(0.3, 0.15, 0.12)); oval(650 + nx, 310 + ny, 5, 3, col(0.3, 0.15, 0.12))
    c.saveGState(); c.translateBy(x: lx, y: ly); let m = CGMutablePath(); m.move(to: CGPoint(x: 595, y: 248)); m.addQuadCurve(to: CGPoint(x: 685, y: 248), control: CGPoint(x: 640, y: 272)); m.addQuadCurve(to: CGPoint(x: 595, y: 248), control: CGPoint(x: 640, y: 215)); c.addPath(m); c.setFillColor(col(0.72, 0.33, 0.32)); c.fillPath(); c.restoreGState(); if light != 1 { c.resetClip(); c.concatenate(c.ctm.inverted()); c.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1 - light)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }; return c.makeImage()!
}

/// Where a made-up person sits: cm from the middle of the screen's top edge, and radians.
public struct Pose { public var x = 0.0, y = 1.0, far = 55.0, yaw = 0.0, pitch = 0.0, tilt = 0.0, light = 1.0; public init(x: Double = 0, y: Double = 1, far: Double = 55, yaw: Double = 0, pitch: Double = 0) { self.x = x; self.y = y; self.far = far; self.yaw = yaw; self.pitch = pitch } }
/// That person looking at a place on the screen, with real sizes: 1.2 cm eyeballs and a 1280-wide camera. The head turns part of the way by itself. One centimetre on the screen moves the pupils less than half a pixel.
public func drawnPerson(_ s: Spot, _ h: Pose, width: Double, jitter: Spot = Spot(0, 0), shut: Bool = false) -> CGImage {
    let ax = atan((s.x - width / 2 - h.x) / h.far), ay = atan((s.y - h.y) / h.far), yaw = h.yaw + 0.25 * ax, pitch = h.pitch + 0.2 * ay, zoom = 55 / h.far
    return drawnFace(-24 * sin(ax - yaw) - jitter.x, -24 * sin(ay - pitch) - jitter.y, shift: CGPoint(x: -h.x * 20 * zoom, y: -(h.y - 1) * 20 * zoom), tilt: h.tilt, zoom: zoom, light: h.light, shut: shut, turn: CGPoint(x: -sin(yaw), y: -sin(pitch)), lids: 0.9)
}
