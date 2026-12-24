import Foundation
/// One practice, kept only if the person ticks the box. It never leaves the Mac.
public struct Practice: Codable { public var samples: [EyeSample], spots: [Spot], dots: [Int], checkSamples: [EyeSample], checkSpots: [Spot], width: Double
    public init(samples: [EyeSample], spots: [Spot], dots: [Int], checkSamples: [EyeSample], checkSpots: [Spot], width: Double) { self.samples = samples; self.spots = spots; self.dots = dots; self.checkSamples = checkSamples; self.checkSpots = checkSpots; self.width = width }
    public static var folder: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Look/practice") }
    public func save() -> Bool { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm.ss"; do { try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); let e = PropertyListEncoder(); e.outputFormat = .binary; try e.encode(self).write(to: Self.folder.appendingPathComponent(f.string(from: Date()) + ".plist")); return true } catch { return false } }
}
extension Practice {
    /// Up to three earlier practices the person chose to keep, about 100 looks from each, dots and check together. Every one adds other light and another seat.
    public static func earlier() -> [(EyeSample, Spot, Int)] {
        let all = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "plist" }.sorted { $0.path > $1.path }.prefix(3)
        return all.enumerated().flatMap { n, f -> [(EyeSample, Spot, Int)] in
            guard let d = try? Data(contentsOf: f), let p = try? PropertyListDecoder().decode(Practice.self, from: d), p.samples.count == p.spots.count, p.checkSamples.count == p.checkSpots.count, p.samples.count == p.dots.count else { return [] }
            var one = zip(p.samples.indices, p.samples).map { ($1, p.spots[$0], 1000 * (n + 1) + p.dots[$0] % 900) }; var id = 900, last: Spot?; for (e, s) in zip(p.checkSamples, p.checkSpots) { if s != last { id += 1; last = s }; one.append((e, s, 1000 * (n + 1) + id)) }
            one = GazeModel.usual(one.map(\.0)).map { one[$0] }; return stride(from: 0, to: one.count, by: max(1, one.count / 100)).compactMap { i in one[i].0.fitted.map { ($0, one[i].1, one[i].2) } } }
    }
}
extension EyeSample {
    /// Eye pictures from an older version of the app, stretched to today's size.
    var fitted: EyeSample? {
        let W = EyeReader.w, H = EyeReader.h; if patch.count == W * H * 2 { return self }; let w = 40, h = 24; guard patch.count == w * h * 2 else { return nil }; var o = [Float](repeating: 0, count: W * H * 2)
        for k in 0..<2 { for y in 0..<H { for x in 0..<W { let fx = min(max((Float(x) + 0.5) * Float(w) / Float(W) - 0.5, 0), Float(w) - 1.001), fy = min(max((Float(y) + 0.5) * Float(h) / Float(H) - 0.5, 0), Float(h) - 1.001), a = Int(fx), b = Int(fy), u = fx - Float(a), v = fy - Float(b), q = k * w * h + b * w + a
            let top = patch[q] * (1 - u) + patch[q + 1] * u, low = patch[q + w] * (1 - u) + patch[q + w + 1] * u; o[(k * H + y) * W + x] = top * (1 - v) + low * v } } }
        return EyeSample(patch: o, face: face, shape: shape, open: open, faceWidth: faceWidth, head: head)
    }
}
/// Where the practice dots go.
public enum Places {
    /// More of them low down, where the eyelids get in the way and mistakes are largest.
    public static func still(_ s: CGSize) -> [Spot] { [(0.05, [0.04, 0.5, 0.96]), (0.3, [0.22, 0.78]), (0.52, [0.04, 0.5, 0.96]), (0.74, [0.24, 0.76]), (0.86, [0.5]), (0.96, [0.04, 0.27, 0.5, 0.73, 0.96])].flatMap { y, x in x.map { Spot($0 * s.width, y * s.height) } } }
    /// A dot to follow, for hundreds of places in little time. On 15 real people, 280 places instead of 16 took a third off the usual miss. Leg 0 goes down the screen in rows, leg 1 comes back up in between, leg 2 goes up and down.
    public static func path(_ s: CGSize, leg: Int) -> [Spot] {
        let l = 0.03, r = 0.97, p: [(Double, Double)] = switch leg { case 0: [(l, 0.05), (r, 0.05), (r, 0.42), (l, 0.42), (l, 0.8), (r, 0.8)]; case 1: [(r, 0.96), (l, 0.96), (l, 0.62), (r, 0.62), (r, 0.23), (l, 0.23)]; default: [(0.08, 0.05), (0.08, 0.96), (0.36, 0.96), (0.36, 0.05), (0.64, 0.05), (0.64, 0.96), (0.92, 0.96), (0.92, 0.05)] }; return p.map { Spot($0.0 * s.width, $0.1 * s.height) } }
    public static let speed = 6.0      // cm a second, slow enough for the eyes to stay on it
    /// Where the dot is after `t` seconds, or nothing when it has arrived.
    public static func along(_ p: [Spot], _ t: Double) -> Spot? { var left = max(0, t) * speed; for (a, b) in zip(p, p.dropFirst()) { let d = a.far(b); if left <= d { let q = left / d; return Spot(a.x + (b.x - a.x) * q, a.y + (b.y - a.y) * q) }; left -= d }; return nil }
    /// For the check afterwards: none of the practice dots, and the bottom is in it.
    public static func check(_ s: CGSize) -> [Spot] { [(0.2, 0.2), (0.8, 0.2), (0.5, 0.4), (0.2, 0.66), (0.8, 0.66), (0.36, 0.92), (0.64, 0.92)].map { Spot($0.0 * s.width, $0.1 * s.height) } }
}
