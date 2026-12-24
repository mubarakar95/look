// Learns one person's eyes from a short look at a set of dots.
import Accelerate
import Foundation

public struct Spot: Equatable, Codable { public var x: Double, y: Double; public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }; public func far(_ o: Spot) -> Double { hypot(x - o.x, y - o.y) } }

/// What was learned from photos of many people (MPIIFaceGaze, non-commercial use only, see README.md): a small picture network from both eyes, the face and the seat to a place on the screen. Made by training/Train.swift.
public struct Everyone { private var mean: [Float], scale: [Float], parts: [[Float]]
    /// Width of each layer: four for the eyes and the full one after them, two for the face and the full one after them, the seat, then three that join it all up.
    private static let shapes = [[24, 1, 9], [24], [32, 24, 9], [32], [48, 32, 9], [48], [64, 48, 9], [64], [3840, 96], [96], [16, 1, 9], [16], [32, 16, 9], [32], [960, 32], [32], [18, 32], [32], [256, 128], [128], [128, 64], [64], [64, 2], [2]], extra = 18
    public init?(_ url: URL?) {
        guard let url, let d = try? Data(contentsOf: url) else { return nil }; let v = d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }, sizes = Self.shapes.map { $0.reduce(1, *) }; guard v.count == 2 + 2 * Self.extra + sizes.reduce(0, +), v[0] == 1000, Int(v[1]) == sizes.count, v.allSatisfy(\.isFinite) else { return nil }
        var at = 2; func next(_ k: Int) -> [Float] { defer { at += k }; return Array(v[at..<at + k]) }; mean = next(Self.extra); scale = next(Self.extra); parts = sizes.map { next($0) }
    }
    public static let shared = Everyone(Bundle.main.url(forResource: "eyes", withExtension: "bin") ?? Bundle.module.url(forResource: "eyes", withExtension: "bin"))
    private static func bend(_ v: [Float]) -> [Float] { v.map { max($0, 0.1 * $0) } }
    /// One layer that looks at 3 by 3 patches.
    private func look(_ x: [Float], _ h: Int, _ w: Int, _ part: Int, _ step: Int) -> ([Float], Int, Int) {
        let s = Self.shapes[part], o = s[0], c = s[1], H = (h - 1) / step + 1, W = (w - 1) / step + 1, n = H * W; var tiles = [Float](repeating: 0, count: c * 9 * n)
        for k in 0..<c { for a in 0..<3 { for b in 0..<3 { let r = (k * 9 + a * 3 + b) * n; for j in 0..<H { let y = j * step + a - 1; guard y >= 0, y < h else { continue }; for i in 0..<W { let z = i * step + b - 1; if z >= 0, z < w { tiles[r + j * W + i] = x[(k * h + y) * w + z] } } } } } }
        var out = [Float](repeating: 0, count: o * n); for k in 0..<o { for i in 0..<n { out[k * n + i] = parts[part + 1][k] } }
        cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, Int32(o), Int32(n), Int32(c * 9), 1, parts[part], Int32(c * 9), tiles, Int32(n), 1, &out, Int32(n)); return (Self.bend(out), H, W)
    }
    private func full(_ x: [Float], _ part: Int, last: Bool = false) -> [Float] { var o = parts[part + 1]; cblas_sgemv(CblasRowMajor, CblasTrans, Int32(x.count), Int32(o.count), 1, parts[part], Int32(o.count), x, 1, 1, &o, 1); return last ? o : Self.bend(o) }
    private func eye(_ p: [Float]) -> [Float] { var x = (p, EyeReader.h, EyeReader.w); for (k, step) in [(0, 1), (2, 2), (4, 1), (6, 2)] { x = look(x.0, x.1, x.2, k, step) }; return full(x.0, 8) }
    /// The best guess for a stranger (cm from the camera), and what the network noticed on the way.
    public func guess(_ e: EyeSample) -> (Spot, [Float])? {
        let n = EyeReader.w * EyeReader.h; guard e.patch.count == 2 * n, e.face.count == 432, e.shape.count == 14 else { return nil }; let left = Array(e.patch[0..<n]); var right = [Float](repeating: 0, count: n); for y in 0..<EyeReader.h { for x in 0..<EyeReader.w { right[y * EyeReader.w + x] = e.patch[n + y * EyeReader.w + EyeReader.w - 1 - x] } }
        var f = (e.face, 18, 24); for k in [10, 12] { f = look(f.0, f.1, f.2, k, 2) }; let seat = vDSP.divide(vDSP.subtract(e.shape.map(Float.init) + e.head.hint, mean), scale)
        let seen = full(full(eye(left) + eye(right) + full(f.0, 14) + full(seat, 16), 18), 20), o = full(seen, 22, last: true); return (Spot(Double(o[0]), Double(o[1])), seen)
    }
}
extension Head { /// Seat: sideways, height, nearness, tilt. Only a hint: real people turn to face the screen when they move, so their eyes already allow for most of it.
    var hint: [Float] { [Float(x / 5), Float(y / 5), Float((gap - 0.1) / 0.015), Float(uy / 0.06)] } }

/// Starts from what many people have in common, then learns what is different about this person (ridge regression on the practice dots).
/// `width` is the screen width in cm; the camera is taken to be in the middle of the top edge.
public struct GazeModel {
    struct Kind { var trained: Double, pixels: Double, calm: Double }
    private var kind = Kind(trained: 0, pixels: 1, calm: 1), weights: [[Double]] = [], centre = Spot(0, 0), mean: [Float] = [], spread: [Float] = [], width: Double, base: Everyone?, stretch = (middle: 0.0, by: 1.0, add: 0.0)
    public private(set) var practiceMiss = 0.0
    public var chosen: String { "\(kind) stretch \(String(format: "%.2f", stretch.by))" }

    /// `dots[i]` says which dot sample i belongs to, so practice scores are always for dots left out.
    public init?(_ all: [EyeSample], at allSpots: [Spot], dots allDots: [Int], width: Double, base: Everyone? = Everyone.shared) {
        self.width = width; let good = Self.usual(all), pick = stride(from: 0, to: good.count, by: max(1, Int((Double(good.count) / 760).rounded(.up)))).map { good[$0] }, samples = pick.map { all[$0] }, spots = pick.map { Spot(allSpots[$0].x - width / 2, allSpots[$0].y) }, dots = pick.map { allDots[$0] }
        // With several threads on a busy Mac, Apple's matrix inversion was wrong about once in 20 times and did not say so (macOS 26.6). One thread is right, and every answer is checked below as well.
        if #available(macOS 15, *) { BLASSetThreading(BLAS_THREADING_SINGLE_THREADED) } else { setenv("VECLIB_MAXIMUM_THREADS", "1", 1) }
        guard samples.count > 40, Set(dots).count >= 6 else { return nil }; let count = samples.count, n = Double(count), guesses = samples.compactMap { base?.guess($0) }; let known = guesses.count == count; self.base = known ? base : nil
        if known { let d = guesses[0].1.count; mean = (0..<d).map { k in guesses.reduce(0) { $0 + $1.1[k] } / Float(count) }; spread = (0..<d).map { k in (guesses.reduce(0) { $0 + ($1.1[k] - mean[k]) * ($1.1[k] - mean[k]) } / Float(count)).squareRoot() + 0.1 } }
        func table(_ v: [[Double]]) -> [Double] { let flat = v.flatMap { $0 }, m = Int32(v[0].count), c = Int32(count); var o = [Double](repeating: 0, count: count * count); cblas_dgemm(CblasRowMajor, CblasNoTrans, CblasTrans, c, c, m, 1, flat, m, flat, m, 0, &o, c); return o }
        let seat = samples.map { Self.seat($0) }, pixels = samples.map { Self.pixels($0) }, inner = known ? guesses.map { noticed($0.1) } : [], tables = (table(seat), table(pixels), known ? table(inner) : []), groups = Dictionary(grouping: dots.indices, by: { dots[$0] }).sorted { $0.key < $1.key }.map(\.value)
        var best = Double.infinity, kept: (Kind, [[Double]], Spot)?, squeeze: [(Double, Double)] = []
        for (trained, share) in known ? [(1.0, 0.0), (1, 0.25), (1, 1)] : [(0.0, 1.0)] {
            let start = trained > 0 ? guesses.map(\.0) : [Spot](repeating: Spot(0, 0), count: count), aim = spots.indices.map { Spot(spots[$0].x - start[$0].x, spots[$0].y - start[$0].y) }, c = Spot(aim.reduce(0) { $0 + $1.x } / n, aim.reduce(0) { $0 + $1.y } / n)
            let table = tables.1.indices.map { tables.0[$0] + share * tables.1[$0] + (trained > 0 ? tables.2[$0] : 0) + 3 }
            // a high number means: trust what was learned from other people, and change little
            for calm in known ? [1, 3, 10, 30, 100, 300, 1000, 5000] : [0.1, 0.3, 1, 3, 10, 30, 100] { var g = table; for i in 0..<count { g[i * count + i] += calm }; guard Self.invert(&g, count) else { continue }; let t = [aim.map { $0.x - c.x }, aim.map { $0.y - c.y }], w = t.map { Self.times(g, $0, count) }
                guard (0..<2).allSatisfy({ a in let back = Self.times(table, w[a], count); return t[a].indices.allSatisfy { abs(back[$0] + calm * w[a][$0] - t[a][$0]) < 0.02 } }) else { continue }
                var miss = 0.0, parts = 0.0, heights: [(Double, Double)] = []
                for b in groups { let m = b.count; var block = b.flatMap { i in b.map { g[i * count + $0] } }; guard Self.invert(&block, m) else { miss = .infinity; break }      // how far off each dot would be if it had not been practised
                    let rx = Self.times(block, b.map { w[0][$0] }, m), ry = Self.times(block, b.map { w[1][$0] }, m); heights.append((b.reduce(0) { $0 + spots[$1].y } / Double(m), (b.reduce(0) { $0 + spots[$1].y } - ry.reduce(0, +)) / Double(m)))
                    for s in stride(from: 0, to: m, by: 12) { let e = min(m, s + 12), z = Double(e - s); miss += hypot(rx[s..<e].reduce(0, +) / z, ry[s..<e].reduce(0, +) / z) * z; parts += z } }
                if parts > 0, miss / parts < best { best = miss / parts; kept = (Kind(trained: trained, pixels: share, calm: calm), w, c); squeeze = heights } }
        }
        guard let kept else { return nil }; kind = kept.0; centre = kept.2; practiceMiss = best
        // Answers are always squeezed a little towards the middle, so the bottom reads too high. The left-out dots show how much; half of it is taken back, which costs least elsewhere.
        let m = Double(squeeze.count), ty = squeeze.reduce(0) { $0 + $1.0 } / m, py = squeeze.reduce(0) { $0 + $1.1 } / m, slope = squeeze.reduce(0) { $0 + ($1.0 - ty) * ($1.1 - py) } / max(squeeze.reduce(0) { $0 + ($1.0 - ty) * ($1.0 - ty) }, 1e-6); stretch = (py, 1 + 0.5 * (1 / min(max(slope, 0.6), 1.05) - 1), 0.5 * (ty - py))
        let root = kind.pixels.squareRoot()
        weights = kept.1.map { w in var o: [Double] = []; for i in 0..<count { let v = seat[i] + pixels[i].map { $0 * root } + (kind.trained > 0 ? inner[i] : []) + [3]; if o.isEmpty { o = [Double](repeating: 0, count: v.count) }; cblas_daxpy(Int32(v.count), w[i], v, 1, &o, 1) }; return o }
    }
    /// Leaves out pictures unlike all the others, such as one eye turned out of sight. They teach the wrong thing.
    static func usual(_ all: [EyeSample]) -> [Int] {
        guard all.count > 40, let n = all.first?.shape.count else { return Array(all.indices) }; var worst = [Double](repeating: 0, count: all.count)
        for k in 0..<n { let v = all.map { $0.shape[k] }, m = v.sorted()[v.count / 2], d = v.map { abs($0 - m) }, s = 1.4826 * d.sorted()[d.count / 2] + 0.01; for i in worst.indices { worst[i] = max(worst[i], d[i] / s) } }
        let ok = all.indices.filter { worst[$0] < 5 }; return ok.count > all.count * 2 / 3 ? ok : all.indices.sorted { worst[$0] < worst[$1] }.prefix(all.count * 2 / 3).sorted()
    }
    private static func seat(_ e: EyeSample) -> [Double] { e.head.hint.map(Double.init) }
    private static func pixels(_ e: EyeSample) -> [Double] { let a = (10 / Double(e.patch.count)).squareRoot(), b = 0.55 * (10 / Double(e.face.count)).squareRoot(); return e.patch.map { Double($0) * a } + e.face.map { Double($0) * b } }
    private func noticed(_ v: [Float]) -> [Double] { v.indices.map { Double((v[$0] - mean[$0]) / spread[$0]) / 4 } }
    private static func invert(_ a: inout [Double], _ size: Int) -> Bool {
        var n = __CLPK_integer(size), m = n, info: __CLPK_integer = 0, u = Int8(85); dpotrf_(&u, &n, &a, &m, &info); guard info == 0 else { return false }; dpotri_(&u, &n, &a, &m, &info); guard info == 0 else { return false }
        for i in 0..<size { for j in 0..<i { let v = a[i * size + j]; a[j * size + i] = v } }; return true
    }
    private static func times(_ a: [Double], _ b: [Double], _ n: Int) -> [Double] { var o = [Double](repeating: 0, count: n); cblas_dgemv(CblasRowMajor, CblasNoTrans, Int32(n), Int32(n), 1, a, Int32(n), b, 1, 0, &o, 1); return o }

    public func look(_ s: EyeSample) -> Spot {
        let g = kind.trained > 0 ? base?.guess(s) : nil, root = kind.pixels.squareRoot(), v = Self.seat(s) + Self.pixels(s).map { $0 * root } + (g.map { noticed($0.1) } ?? []) + [1]
        let y = (g?.0.y ?? 0) + centre.y + vDSP.dot(v, weights[1])
        return Spot(width / 2 + (g?.0.x ?? 0) + centre.x + vDSP.dot(v, weights[0]), stretch.middle + (y - stretch.middle) * stretch.by + stretch.add)
    }
}

/// Corrects slow drift from things the person really did: a letter that ended up in a word, a card that was chosen, a click with the mouse. Nearby lessons and recent ones count most.
public struct Lessons { struct One { var at: Spot, off: Spot, time: Double, fuzz: Double }; private var list: [One] = [], ax: [Double] = [], ay: [Double] = [], odd: Spot?
    public init() {}
    public var count: Int { list.count }
    private static func near(_ a: Spot, _ b: Spot) -> Double { let d = a.far(b); return 2 * (0.6 + 0.4 * exp(-d * d / 72)) }
    /// How much to move a gaze that was measured at `p`.
    public func shift(_ p: Spot) -> Spot { var s = Spot(0, 0); for (i, l) in list.enumerated() { let k = Self.near(p, l.at); s.x += k * ax[i]; s.y += k * ay[i] }; return s }
    /// The gaze was measured at `at`, but the person was looking at `truth`. Returns how far off the corrected gaze was, or nothing if the lesson looks like a mistake.
    @discardableResult public mutating func learn(_ at: Spot, _ truth: Spot, _ time: Double, fuzz: Double = 1) -> Double? {
        let s = shift(at), left = Spot(truth.x - at.x - s.x, truth.y - at.y - s.y), size = left.far(Spot(0, 0)); guard size < 9 else { return nil }
        if size > 3.5 { if let o = odd, o.far(left) < 2 { list = [] } else { odd = left; return nil } }      // one strange lesson is ignored; two that agree mean something changed, so start again
        odd = nil; list.append(One(at: at, off: Spot(truth.x - at.x, truth.y - at.y), time: time, fuzz: fuzz)); if list.count > 40 { list.removeFirst() }
        let n = list.count; var a = [Double](repeating: 0, count: n * n); for i in 0..<n { for j in 0..<n { a[i * n + j] = Self.near(list[i].at, list[j].at) }; let old = (time - list[i].time) / 90; a[i * n + i] += list[i].fuzz * list[i].fuzz * (1 + old) }
        var b = list.map(\.off.x) + list.map(\.off.y), m = __CLPK_integer(n), l = m, k = m, two: __CLPK_integer = 2, info: __CLPK_integer = 0, u = Int8(85); dposv_(&u, &m, &two, &a, &l, &b, &k, &info); if info == 0 { ax = Array(b[0..<n]); ay = Array(b[n...]) } else { list = []; ax = []; ay = [] }
        return size
    }
}

/// Steady when the eyes rest, quick when they jump (One Euro filter, Casiez et al. 2012).
public struct Steady { var last: (t: Double, x: Double, y: Double, dx: Double, dy: Double)?
    public init() {}
    public mutating func add(_ p: Spot, _ t: Double) -> Spot {
        guard let l = last, t > l.t, t - l.t < 0.4 else { last = (t, p.x, p.y, 0, 0); return p }
        let dt = t - l.t, a = { (cut: Double) in 1 / (1 + 1 / (2 * .pi * cut * dt)) }, dx = l.dx + a(1) * ((p.x - l.x) / dt - l.dx), dy = l.dy + a(1) * ((p.y - l.y) / dt - l.dy), k = a(0.7 + 0.05 * hypot(dx, dy)), x = l.x + k * (p.x - l.x), y = l.y + k * (p.y - l.y)
        last = (t, x, y, dx, dy); return Spot(x, y)
    }
}
