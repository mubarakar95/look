// A made-up person in front of a laptop, with real sizes: 55 cm away, 1.2 cm eyeballs, a 1280-wide camera. One centimetre on the screen moves the pupils less than half a pixel.
import AppKit
import GazeCore

final class Person {
    let reader = EyeReader(), screen: CGSize; var seat = Pose(), lost = 0; private let grain: [Int8]
    init(_ s: CGSize) { screen = s; grain = (0..<(1 << 20)).map { _ in Int8(max(-9, min(9, normal() * 2.5))) }; seat = Pose(x: normal(), y: 1 + normal(), far: 55 + normal() * 4, yaw: normal() * 0.04, pitch: normal() * 0.04) }
    /// The same seat with small natural swaying.
    func sway(_ k: Double = 1) -> Pose { var h = seat; h.x += normal() * 0.3 * k; h.y += normal() * 0.15 * k; h.far += normal() * 0.3 * k; h.yaw += normal() * 0.012 * k; h.pitch += normal() * 0.012 * k; h.tilt += normal() * 0.01 * k; return h }
    func shifted() { let dx = normal() * 2; seat.x += dx; seat.yaw -= 0.8 * atan(dx / 55); seat.y += normal() * 0.8; seat.far += normal() * 3; seat.yaw += normal() * 0.06; seat.pitch += normal() * 0.05; seat.tilt += normal() * 0.03; seat.light = 1 - abs(normal()) * 0.08 }
    func see(_ s: Spot, _ h: Pose, shut: Bool = false) -> EyeSample? {
        let im = drawnPerson(s, h, width: screen.width, jitter: Spot(normal() * 0.12, normal() * 0.12), shut: shut)             // the eyes are never perfectly still
        let w = im.width, t = im.height, c = CGContext(data: nil, width: w, height: t, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!; c.draw(im, in: CGRect(x: 0, y: 0, width: w, height: t))
        let p = c.data!.assumingMemoryBound(to: UInt8.self), from = Int.random(in: 0..<100_000, using: &dice); for i in 0..<(w * t) { p[i] = UInt8(max(0, min(255, Int(p[i]) + Int(grain[(i + from) & 0xfffff])))) }
        let r = reader.read(im, Grey(base: p, width: w, height: t, rowBytes: w)); if r == nil { lost += 1 }; return r
    }
}

/// Runs the app's own eye reader over the MPIIFaceGaze photos (real people on their own laptops) and writes the numbers, one row of floats for each photo.
func photos(_ folder: String, _ person: String, _ size: [Double], _ out: String) {
    let root = URL(fileURLWithPath: folder).appendingPathComponent(person), lines = (try! String(contentsOf: root.appendingPathComponent("\(person).txt"), encoding: .utf8)).split(separator: "\n"), reader = EyeReader(); var rows = Data(), lost = 0, made = 0
    for l in lines { autoreleasepool { let v = l.split(separator: " "); guard let src = CGImageSourceCreateWithURL(root.appendingPathComponent(String(v[0])) as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(src, 0, nil) else { lost += 1; return }
        let w = im.width, h = im.height, c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!; c.draw(im, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let e = reader.read(im, Grey(base: c.data!.assumingMemoryBound(to: UInt8.self), width: w, height: h, rowBytes: w)) else { lost += 1; return }; made += 1
        let day = Double(v[0].dropFirst(3).prefix(2))!, x = Double(v[1])! / size[0] * size[2], y = Double(v[2])! / size[1] * size[3], meta = [day, x, y, size[2], size[3], e.head.x, e.head.y, e.head.gap, e.head.ux, e.head.uy, e.open] + e.shape
        for f in meta.map(Float.init) + e.patch + e.face { withUnsafeBytes(of: f) { rows.append(contentsOf: $0) } } } }
    try! rows.write(to: URL(fileURLWithPath: out)); print(person, "read", made, "no face", lost)
}

/// Scores the app's own learning on real people from `photos`: practise on 70 photos taken close together, then look at others from the same time, and from later days. The network must not have seen this person.
func real(_ rows: String, _ net: String) {
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: rows)) else { print("no file"); return }; let f = d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }, w = 25 + EyeReader.w * EyeReader.h * 2 + 432, n = f.count / w, base = net == "none" ? nil : Everyone(URL(fileURLWithPath: net)); if net != "none" && base == nil { print("FAIL could not read the network"); return }
    func row(_ i: Int) -> (EyeSample, Spot, Double) { let r = Array(f[i * w..<(i + 1) * w]), m = r.map(Double.init); return (EyeSample(patch: Array(r[25..<(w - 432)]), face: Array(r[(w - 432)...]), shape: Array(m[11..<25]), open: m[10], faceWidth: m[7], head: Head(x: m[5], y: m[6], gap: m[7], ux: m[8], uy: m[9])), Spot(m[1], m[2]), m[0]) }
    let all = (0..<n).map(row).filter { $0.0.patch.allSatisfy(\.isFinite) }.enumerated().sorted { ($0.element.2, $0.offset) < ($1.element.2, $1.offset) }.map(\.element), W = Double(f[3]), H = Double(f[4]); var line: [String] = [], total = [0.0, 0, 0, 0, 0, 0, 0, 0]
    for _ in 0..<8 { let a = Int.random(in: 0..<(all.count - 210), using: &dice), block = Array(all[a..<(a + 112)]).shuffled(using: &dice), later = (0..<120).map { all[(a + 112 + $0) % all.count] }; guard let m = GazeModel(block[0..<70].map(\.0), at: block[0..<70].map(\.1), dots: Array(0..<70), width: W, base: base) else { print("FAIL no answer"); return }
        for (k, set) in [Array(block[70...]), later].enumerated() { let e = set.map { r -> (Double, Double, Bool) in let g = m.look(r.0); return (g.far(r.1), g.y - r.1.y, r.1.y > H * 0.8) }, low = e.filter(\.2); total[k * 4] += e.reduce(0) { $0 + $1.0 } / Double(e.count) / 8; total[k * 4 + 1] += low.reduce(0) { $0 + $1.0 }; total[k * 4 + 2] += low.reduce(0) { $0 + $1.1 }; total[k * 4 + 3] += Double(low.count) } }
    // like the app: practise in four seats, then sit down in a fifth
    var moved = 0.0; for _ in 0..<8 { var p: [(EyeSample, Spot, Double)] = [], id: [Int] = []; for k in 0..<4 { let a = Int.random(in: 0..<(all.count - 60), using: &dice); p += all[a..<(a + 50)]; id += (0..<50).map { k * 100 + $0 } }; let a = Int.random(in: 0..<(all.count - 110), using: &dice); guard let m = GazeModel(p.map(\.0), at: p.map(\.1), dots: id, width: W, base: base) else { print("FAIL no answer"); return }; moved += all[a..<(a + 100)].reduce(0) { $0 + m.look($1.0).far($1.1) } / 800 }; line.append(String(format: "new seat %.2f", moved))
    for (k, t) in ["same", "later"].enumerated() { line.append(String(format: "%@ %.2f bottom %.2f (%+.2f)", t, total[k * 4], total[k * 4 + 1] / total[k * 4 + 3], total[k * 4 + 2] / total[k * 4 + 3])) }; print("REAL", URL(fileURLWithPath: rows).deletingPathExtension().lastPathComponent, line.joined(separator: " | "))
}
