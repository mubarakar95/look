// Teaches a small picture network where people look, on the Mac's own graphics chip. No Python packages, nothing to download but the photos.
//   swiftc -O training/Train.swift -o out/train
//   out/train ROWS OUT --leave p00,p05     train on everyone else, write OUT/p00.net, OUT/p05.net and what the network says about them (OUT/p00.say)
//   out/train ROWS OUT --all               train on everyone: OUT/eyes.bin, for the app
// ROWS holds one file for each person, made by `Check photos` from MPIIFaceGaze (CC BY-NC-SA 4.0). Weights trained on it are for non-commercial use.
import Foundation
import Metal
import MetalPerformanceShadersGraph

let eh = 24, ew = 40, fh = 18, fw = 24, eyes = 2 * eh * ew, pic = eyes + fh * fw, extra = 18, inputs = pic + extra, row = 25 + pic
setvbuf(stdout, nil, _IONBF, 0)
struct Dice { var s: UInt64; mutating func next() -> Float { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Float(s >> 40) / Float(1 << 24) }
    mutating func normal() -> Float { (-2 * log(max(next(), 1e-7))).squareRoot() * cos(2 * .pi * next()) }; mutating func below(_ n: Int) -> Int { min(n - 1, Int(next() * Float(n))) } }
let args = CommandLine.arguments; func opt(_ n: String) -> String? { args.firstIndex(of: n).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
let rows = args[1], out = args[2], leave = (opt("--leave") ?? "").split(separator: ",").map(String.init), epochs = Int(opt("--epochs") ?? "30")!, batch = 256
var dice = Dice(s: 88172645463325252 &+ UInt64(opt("--seed") ?? "1")! &* 7919); for _ in 0..<20 { _ = dice.next() }

// ---- the photos, as numbers ----
struct Person { var name: String, x: [Float16], y: [Float], count: Int }      // half-size numbers, to fit in 8 GB
func load(_ f: String) -> Person {
    let d = try! Data(contentsOf: URL(fileURLWithPath: rows + "/" + f), options: .alwaysMapped); return d.withUnsafeBytes { raw in let v = raw.bindMemory(to: Float.self), n = v.count / row; var x: [Float16] = [], y: [Float] = [], kept = 0; x.reserveCapacity(n * inputs)
    for i in 0..<n { let r = v[(i * row)..<((i + 1) * row)], o = i * row; guard r.allSatisfy(\.isFinite) else { continue }; for k in (o + 25)..<(o + row) { x.append(Float16(v[k])) }; for k in (o + 11)..<(o + 25) { x.append(Float16(v[k])) }; x += [v[o + 5] / 5, v[o + 6] / 5, (v[o + 7] - 0.1) / 0.015, v[o + 9] / 0.06].map { Float16($0) }; y += [v[o + 1] - v[o + 3] / 2, v[o + 2]]; kept += 1 }
    return Person(name: String(f.dropLast(4)), x: x, y: y, count: kept) } }
let files = try! FileManager.default.contentsOfDirectory(atPath: rows).filter { $0.hasPrefix("p") && $0.hasSuffix(".bin") }.sorted(), all = files.map(load), taught = all.filter { !leave.contains($0.name) }; try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
let Y = taught.flatMap(\.y), starts = taught.reduce(into: [0]) { $0.append($0.last! + $1.count) }, who = taught.enumerated().flatMap { [Int32](repeating: Int32($0.offset), count: $0.element.count) }, total = who.count, people = taught.count * 2
var mean = [Float](repeating: 0, count: extra), scale = mean; for k in 0..<extra { var a = 0.0, b = 0.0; for p in taught { for i in 0..<p.count { let v = Double(p.x[i * inputs + pic + k]); a += v; b += v * v } }; a /= Double(total); mean[k] = Float(a); scale[k] = Float((b / Double(total) - a * a).squareRoot()) + 0.05 }

/// One photo with the crop a little off, other light, noise, and half the time in a mirror.
func disturb(_ from: Int, _ whose: Int, _ to: UnsafeMutablePointer<Float>) -> Bool {
    let flip = dice.next() < 0.5, gain = 1 + 0.2 * dice.normal(), gamma = 0.25 * dice.normal()
    taught[whose].x.withUnsafeBufferPointer { x in let p = x.baseAddress! + (from - starts[whose]) * inputs; let same = (0.94 + 0.12 * dice.next(), 1.6 * (dice.next() - 0.5))
        for (at, src, h, w) in [(0, flip ? eh * ew : 0, eh, ew), (eh * ew, flip ? 0 : eh * ew, eh, ew), (eyes, eyes, fh, fw)] {
            let q = p + src, o = to + at, zoom = same.0 + 0.04 * (dice.next() - 0.5), dx = 2.4 * (dice.next() - 0.5), dy = same.1 + 1.0 * (dice.next() - 0.5), sx = 0.2 * dice.normal(), sy = 0.2 * dice.normal(), add = 0.1 * dice.normal(), cx = Float(w - 1) / 2, cy = Float(h - 1) / 2
            for j in 0..<h { for i in 0..<w { let fx = min(max((Float(flip ? w - 1 - i : i) - cx) * zoom + cx + dx, 0), Float(w) - 1.001), fy = min(max((Float(j) - cy) * zoom + cy + dy, 0), Float(h) - 1.001), a = Int(fx), b = Int(fy), u = fx - Float(a), v = fy - Float(b)
                var g = (Float(q[b * w + a]) * (1 - u) + Float(q[b * w + a + 1]) * u) * (1 - v) + (Float(q[(b + 1) * w + a]) * (1 - u) + Float(q[(b + 1) * w + a + 1]) * u) * v; g += gamma * (g * g - 1) * 0.3; o[j * w + i] = g * gain + add + sx * (Float(i) / cx - 1) + sy * (Float(j) / cy - 1) + 0.06 * (dice.next() + dice.next() - 1) * 2.4 } } }
        let s = p + pic, o = to + pic; for k in 0..<extra { o[k] = Float(s[k]) }
        if flip { for (a, b) in [(0, 5), (5, 0)] { for k in 0..<5 { o[a + k] = Float(s[b + k]) }; o[a] *= -1; o[a + 2] = 1 - o[a + 2] }; o[10] *= -1; o[12] *= -1; o[14] *= -1; o[17] *= -1 }
        for k in 0..<extra { o[k] = (o[k] - mean[k]) / scale[k] + 0.05 * dice.normal() } }
    return flip }

// ---- the network ----
let graph = MPSGraph(), gpu = MTLCreateSystemDefaultDevice()!, queue = gpu.makeCommandQueue()!; var held: [(String, MPSGraphTensor, [Int])] = []
func weights(_ n: String, _ s: [Int], _ sd: Float) -> MPSGraphTensor { let c = s.reduce(1, *), v = (0..<c).map { _ in dice.normal() * sd }; let t = graph.variable(with: v.withUnsafeBytes { Data($0) }, shape: s as [NSNumber], dataType: .float32, name: n); held.append((n, t, s)); return t }
func c(_ v: Double) -> MPSGraphTensor { graph.constant(v, dataType: .float32) }
let input = graph.placeholder(shape: [-1, inputs as NSNumber], dataType: .float32, name: "x"), goal = graph.placeholder(shape: [-1, 2], dataType: .float32, name: "y"), person = graph.placeholder(shape: [-1], dataType: .int32, name: "who"), rate = graph.placeholder(shape: [1], dataType: .float32, name: "rate"), turn = graph.placeholder(shape: [1], dataType: .float32, name: "turn")
func part(_ a: Int, _ n: Int) -> MPSGraphTensor { graph.sliceTensor(input, dimension: 1, start: a, length: n, name: nil) }
func bend(_ t: MPSGraphTensor) -> MPSGraphTensor { graph.leakyReLU(with: t, alpha: 0.1, name: nil) }
struct Conv { let w, b: MPSGraphTensor, stride: Int; init(_ n: String, _ i: Int, _ o: Int, _ s: Int) { w = weights(n + ".w", [o, i, 3, 3], (2 / Float(i * 9)).squareRoot()); b = weights(n + ".b", [1, o, 1, 1], 0); stride = s }
    func callAsFunction(_ t: MPSGraphTensor) -> MPSGraphTensor { let d = MPSGraphConvolution2DOpDescriptor(strideInX: stride, strideInY: stride, dilationRateInX: 1, dilationRateInY: 1, groups: 1, paddingLeft: 1, paddingRight: 1, paddingTop: 1, paddingBottom: 1, paddingStyle: .explicit, dataLayout: .NCHW, weightsLayout: .OIHW)!; return bend(graph.addition(graph.convolution2D(t, weights: w, descriptor: d, name: nil), b, name: nil)) } }
struct Full { let w, b: MPSGraphTensor; init(_ n: String, _ i: Int, _ o: Int, _ g: Float = 2) { w = weights(n + ".w", [i, o], (g / Float(i)).squareRoot()); b = weights(n + ".b", [1, o], 0) }
    func callAsFunction(_ t: MPSGraphTensor) -> MPSGraphTensor { graph.addition(graph.matrixMultiplication(primary: t, secondary: w, name: nil), b, name: nil) } }
/// While training, a share of the numbers is hidden at random, so the network cannot lean on any one of them.
var training = true; let hide = Double(opt("--drop") ?? "0.2")!; func drop(_ t: MPSGraphTensor, _ k: Double) -> MPSGraphTensor { guard training else { return t }; let r = graph.randomUniformTensor(withShape: [batch as NSNumber, t.shape![1]], name: nil); return graph.multiplication(t, graph.multiplication(graph.cast(graph.greaterThan(r, c(k), name: nil), to: .float32, name: "kept"), c(1 / (1 - k)), name: nil), name: nil) }
func flat(_ t: MPSGraphTensor, _ n: Int) -> MPSGraphTensor { graph.reshape(t, shape: [-1, n as NSNumber], name: nil) }
// both eyes go through the same layers; the second is mirrored first, so that they look alike
let e1 = Conv("e1", 1, 24, 1), e2 = Conv("e2", 24, 32, 2), e3 = Conv("e3", 32, 48, 1), e4 = Conv("e4", 48, 64, 2), e5 = Full("e5", 64 * 6 * 10, 96), f1 = Conv("f1", 1, 16, 2), f2 = Conv("f2", 16, 32, 2), f3 = Full("f3", 32 * 5 * 6, 32), s1 = Full("s1", extra, 32), j1 = Full("j1", 96 * 2 + 64, 128), j2 = Full("j2", 128, 64), last = Full("last", 64, 2, 0.1)
func network() -> (MPSGraphTensor, MPSGraphTensor) {
func eye(_ t: MPSGraphTensor) -> MPSGraphTensor { bend(e5(drop(flat(e4(e3(e2(e1(t)))), 64 * 6 * 10), 0.1))) }
func image(_ a: Int, _ h: Int, _ w: Int) -> MPSGraphTensor { graph.reshape(part(a, h * w), shape: [-1, 1, h as NSNumber, w as NSNumber], name: nil) }
let left = eye(image(0, eh, ew)), right = eye(graph.reverse(image(eh * ew, eh, ew), axes: [3], name: nil)), face = bend(f3(drop(flat(f2(f1(image(eyes, fh, fw))), 32 * 5 * 6), 0.1))), seat = bend(s1(part(pic, extra)))
let seen = bend(j2(drop(bend(j1(drop(graph.concatTensors([left, right, face, seat], dimension: 1, name: nil), hide))), hide))); return (last(seen), seen) }
let (say, seen) = network(), count = held.count; training = false; let (sayNow, seenNow) = network()
// Everyone's eyes sit and turn a little differently, so in training each person gets a small correction of their own. It is thrown away: the app learns a new one from your practice.
let own = weights("own", [people, 65 * 2], 0), mine = graph.reshape(graph.gather(withUpdatesTensor: own, indicesTensor: person, axis: 0, batchDimensions: 0, name: nil), shape: [-1, 65, 2], name: nil), ones = graph.addition(graph.multiplication(graph.sliceTensor(seen, dimension: 1, start: 0, length: 1, name: nil), c(0), name: nil), c(1), name: nil)
let fix = graph.reshape(graph.matrixMultiplication(primary: graph.reshape(graph.concatTensors([ones, graph.multiplication(seen, c(0.3), name: nil)], dimension: 1, name: nil), shape: [-1, 1, 65], name: nil), secondary: mine, name: nil), shape: [-1, 2], name: nil)
let miss = graph.subtraction(graph.addition(say, fix, name: nil), goal, name: nil), soft = graph.multiplication(graph.squareRoot(with: graph.addition(graph.square(with: graph.multiplication(miss, c(0.5), name: nil), name: nil), c(1), name: nil), name: nil), c(4), name: nil)
let loss = graph.addition(graph.mean(of: soft, axes: [0, 1], name: nil), graph.multiplication(graph.reductionSum(with: graph.square(with: own, name: nil), axes: [0, 1], name: nil), c(2e-4), name: nil), name: nil)
let grads = graph.gradients(of: loss, with: held.map(\.1), name: nil); var steps: [MPSGraphOperation] = []
for (n, t, s) in held { let g = grads[t]!, zero = [Float](repeating: 0, count: s.reduce(1, *)).withUnsafeBytes { Data($0) }, m = graph.variable(with: zero, shape: s as [NSNumber], dataType: .float32, name: nil), v = graph.variable(with: zero, shape: s as [NSNumber], dataType: .float32, name: nil)
    let m2 = graph.addition(graph.multiplication(m, c(0.9), name: nil), graph.multiplication(g, c(0.1), name: nil), name: nil), v2 = graph.addition(graph.multiplication(v, c(0.999), name: nil), graph.multiplication(graph.square(with: g, name: nil), c(0.001), name: nil), name: nil)
    let a = graph.division(m2, graph.subtraction(c(1), graph.power(c(0.9), turn, name: nil), name: nil), name: nil), b = graph.division(v2, graph.subtraction(c(1), graph.power(c(0.999), turn, name: nil), name: nil), name: nil); var step = graph.division(a, graph.addition(graph.squareRoot(with: b, name: nil), c(1e-5), name: nil), name: nil)
    step = graph.clamp(step, min: c(-3), max: c(3), name: nil)      // no single step may be wild: one bad batch once undid a whole training
    if n.hasSuffix(".w") { step = graph.addition(step, graph.multiplication(t, c(Double(opt("--shrink") ?? "0.02")!), name: nil), name: nil) }
    steps += [graph.assign(m, tensor: m2, name: nil), graph.assign(v, tensor: v2, name: nil), graph.assign(t, tensor: graph.subtraction(t, graph.reshape(graph.multiplication(step, rate, name: nil), shape: s as [NSNumber], name: nil), name: nil), name: nil)] }

// ---- training ----
let device = MPSGraphDevice(mtlDevice: gpu); func give(_ v: [Float], _ s: [Int]) -> MPSGraphTensorData { MPSGraphTensorData(device: device, data: v.withUnsafeBytes { Data($0) }, shape: s as [NSNumber], dataType: .float32) }
func numbers(_ d: MPSGraphTensorData) -> [Float] { let n = d.shape.reduce(1) { $0 * $1.intValue }; var o = [Float](repeating: 0, count: n); d.mpsndarray().readBytes(&o, strideBytes: nil); return o }
let per = total / batch, turns = epochs * per, began = Date(); var order = Array(0..<total), n = 0, sum: Float = 0, sums = 0
var bx = [Float](repeating: 0, count: batch * inputs)
for e in 0..<epochs { for i in stride(from: total - 1, to: 0, by: -1) { order.swapAt(i, dice.below(i + 1)) }
    for b in 0..<per { autoreleasepool { var by = [Float](repeating: 0, count: batch * 2), bw = [Int32](repeating: 0, count: batch)
        bx.withUnsafeMutableBufferPointer { p in for i in 0..<batch { let r = order[b * batch + i], f = disturb(r, Int(who[r]), p.baseAddress! + i * inputs); by[i * 2] = f ? -Y[r * 2] : Y[r * 2]; by[i * 2 + 1] = Y[r * 2 + 1]; bw[i] = who[r] + (f ? Int32(taught.count) : 0) } }
        n += 1; let lr = Float(opt("--rate") ?? "0.001")! * min(1, Float(n) / 200) * (0.5 + 0.5 * cos(.pi * Float(n) / Float(turns)))
        let r = graph.run(with: queue, feeds: [input: give(bx, [batch, inputs]), goal: give(by, [batch, 2]), person: MPSGraphTensorData(device: device, data: bw.withUnsafeBytes { Data($0) }, shape: [batch as NSNumber], dataType: .int32), rate: give([lr], [1]), turn: give([Float(n)], [1])], targetTensors: [loss], targetOperations: steps)
        if n % 20 == 0 { sum += numbers(r[loss]!)[0]; sums += 1 } } }
    if e % 5 == 4 || e < 3 || e == epochs - 1 { print("\(leave.joined(separator: ",")) round \(e + 1): loss \(sum / Float(max(1, sums))), \(Int(Date().timeIntervalSince(began))) s"); sum = 0; sums = 0 } }

// ---- writing it down ----
let kept = graph.run(with: queue, feeds: [:], targetTensors: held[0..<count].map(\.1), targetOperations: nil); var file: [Float] = [1000, Float(count)] + mean + scale; for h in held[0..<count] { file += numbers(kept[h.1]!) }
let bytes = file.withUnsafeBytes { Data($0) }; for n in leave.isEmpty ? ["eyes.bin"] : leave.map({ $0 + ".net" }) { try! bytes.write(to: URL(fileURLWithPath: out + "/" + n)) }
func judge(_ p: Person, _ to: String) { var o: [Float] = []; for a in stride(from: 0, to: p.count, by: 500) { autoreleasepool { let m = min(500, p.count - a); var x = p.x[(a * inputs)..<((a + m) * inputs)].map(Float.init); for i in 0..<m { for k in 0..<extra { x[i * inputs + pic + k] = (x[i * inputs + pic + k] - mean[k]) / scale[k] } }
    let r = graph.run(with: queue, feeds: [input: give(x, [m, inputs])], targetTensors: [sayNow, seenNow], targetOperations: nil), s = numbers(r[sayNow]!), h = numbers(r[seenNow]!); for i in 0..<m { o += s[(i * 2)..<(i * 2 + 2)]; o += h[(i * 64)..<(i * 64 + 64)] } } }
    try! o.withUnsafeBytes { Data($0) }.write(to: URL(fileURLWithPath: to)) }
for p in all where leave.contains(p.name) { judge(p, out + "/" + p.name + ".say") }
if let also = opt("--also") { judge(load(also), out + "/" + (leave.first ?? "all") + ".me.say") }
print("done in \(Int(Date().timeIntervalSince(began))) s, \(file.count) numbers")
