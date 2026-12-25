// From a camera picture to numbers that describe where the eyes point. Nothing is saved or sent.
import Accelerate
import CoreGraphics
import Foundation
import Vision

/// A grey picture, first row at the top.
public struct Grey { public let base: UnsafePointer<UInt8>, width: Int, height: Int, rowBytes: Int
    public init(base: UnsafePointer<UInt8>, width: Int, height: Int, rowBytes: Int) { self.base = base; self.width = width; self.height = height; self.rowBytes = rowBytes }
    func at(_ x: Double, _ y: Double) -> Float {
        let cx = min(max(x, 0), Double(width - 2)), cy = min(max(y, 0), Double(height - 2)), i = Int(cx), j = Int(cy), fx = Float(cx - Double(i)), fy = Float(cy - Double(j)), p = base + j * rowBytes + i
        return (Float(p[0]) * (1 - fx) + Float(p[1]) * fx) * (1 - fy) + (Float(p[rowBytes]) * (1 - fx) + Float(p[rowBytes + 1]) * fx) * fy
    }
}
/// Where the head is, worked out from how big and where the eyes are in the picture. Eyes are about 6.3 cm apart, which gives real centimetres.
public struct Head: Codable { public var x: Double, y: Double, gap: Double, ux: Double, uy: Double
    public init(x: Double, y: Double, gap: Double, ux: Double, uy: Double) { self.x = x; self.y = y; self.gap = gap; self.ux = ux; self.uy = uy } }      // x right and y down from the camera, gap = distance between the eyes as a share of the picture, u = tilt
public struct EyeSample: Codable { public var patch: [Float], face: [Float], shape: [Double], open: Double, faceWidth: Double, head: Head
    public init(patch: [Float], face: [Float], shape: [Double], open: Double, faceWidth: Double, head: Head) { self.patch = patch; self.face = face; self.shape = shape; self.open = open; self.faceWidth = faceWidth; self.head = head } }

extension EyeSample { /// Where the tip of the nose is, in centimetres, x to the person's right and y down. It moves about 2 mm for each degree the head turns, and the camera sees it far more steadily than the eyes.
    public var nose: Spot { Spot(head.x - shape[10] / 2 * 6.3, head.y + shape[11] / 2 * 6.3) } }

public final class EyeReader {
    public static let w = 40, h = 24
    private let request: VNDetectFaceLandmarksRequest = { let r = VNDetectFaceLandmarksRequest(); r.revision = VNDetectFaceLandmarksRequestRevision3; r.constellation = .constellation76Points; return r }()
    private let sequence = VNSequenceRequestHandler()
    public init() {}

    public func read(_ image: CGImage, _ grey: Grey) -> EyeSample? { try? VNImageRequestHandler(cgImage: image).perform([request]); return take(grey) }
    public func read(_ buffer: CVPixelBuffer, _ grey: Grey) -> EyeSample? { try? sequence.perform([request], on: buffer); return take(grey) }

    /// Cuts a small upright picture out of a tilted face. Each point is the average of four. In small steps, because older Swift compilers give up on long sums.
    private static func crop(_ grey: Grey, _ c: (Double, Double), _ ux: Double, _ uy: Double, step: Double, w: Int, h: Int, left: Double, top: Double) -> [Float] {
        var out: [Float] = []; out.reserveCapacity(w * h); let q: Double = step / 4
        for y in 0..<h {
            let v: Double = top + Double(y) * step
            for x in 0..<w {
                let u: Double = left + Double(x) * step
                var sum: Float = 0
                for k in 0..<4 {
                    let a: Double = k % 2 == 0 ? u - q : u + q
                    let b: Double = k < 2 ? v - q : v + q
                    let px: Double = c.0 + a * ux - b * uy
                    let py: Double = c.1 + a * uy + b * ux
                    sum += grey.at(px, py)
                }
                out.append(sum / 4)
            }
        }
        return out
    }

    /// Evens out light and contrast, so a dark room and a bright one look alike.
    private static func even(_ p: [Float]) -> [Float] {
        let n = Float(p.count); var sum: Float = 0; for v in p { sum += v }
        let mean: Float = sum / n; var spread: Float = 0; for v in p { let d: Float = v - mean; spread += d * d }
        let sd: Float = max((spread / n).squareRoot(), 4); return p.map { (v: Float) -> Float in (v - mean) / sd }
    }

    private func take(_ grey: Grey) -> EyeSample? {
        guard let face = request.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }), let marks = face.landmarks, let a = marks.leftEye, let b = marks.rightEye, let nose = marks.noseCrest ?? marks.nose, let lips = marks.outerLips else { return nil }
        let size = CGSize(width: grey.width, height: grey.height)
        func points(_ r: VNFaceLandmarkRegion2D) -> [(Double, Double)] { r.pointsInImage(imageSize: size).map { (Double($0.x), Double(grey.height) - Double($0.y)) } }
        func middle(_ p: [(Double, Double)]) -> (Double, Double) { let n = Double(p.count); return (p.reduce(0) { $0 + $1.0 } / n, p.reduce(0) { $0 + $1.1 } / n) }
        let eyes = [points(a), points(b)], centres = eyes.map(middle), dx = centres[1].0 - centres[0].0, dy = centres[1].1 - centres[0].1, gap = hypot(dx, dy); guard gap > 40 else { return nil }
        let ux = dx / gap, uy = dy / gap                                                   // along the line between the eyes, so a tilted head is straightened
        var patch: [Float] = [], shape: [Double] = [], open = 0.0
        for (i, eye) in eyes.enumerated() {
            let l = eye.min { ($0.0 * ux + $0.1 * uy) < ($1.0 * ux + $1.1 * uy) }!, r = eye.max { ($0.0 * ux + $0.1 * uy) < ($1.0 * ux + $1.1 * uy) }!, c = ((l.0 + r.0) / 2, (l.1 + r.1) / 2)      // between the corners, which stay put when the lid drops
            let along = eye.map { ($0.0 - c.0) * ux + ($0.1 - c.1) * uy }, across = eye.map { -($0.0 - c.0) * uy + ($0.1 - c.1) * ux }
            let wide = max(along.max()! - along.min()!, 1), tall = across.max()! - across.min()!, mid = (along.max()! + along.min()!) / 2; open += tall / wide / 2
            // cut out the eye at one fixed size, tied to the distance between the eyes
            let step: Double = gap * 0.7 / Double(Self.w), cut: [Float] = Self.crop(grey, c, ux, uy, step: step, w: Self.w, h: Self.h, left: mid - Double(Self.w - 1) / 2 * step, top: -Double(Self.h - 1) / 2 * step)
            patch += Self.even(cut)
            // where the dark centre sits inside the eye
            var sx = 0.0, sy = 0.0, s = 0.0; for y in 6..<Self.h - 6 { for x in 7..<Self.w - 7 { let k = Double(max(0, -patch[patch.count - cut.count + y * Self.w + x] - 0.9)); s += k; sx += k * Double(x); sy += k * Double(y) } }
            let p = (i == 0 ? marks.leftPupil : marks.rightPupil).map { middle(points($0)) } ?? c
            shape += [((p.0 - c.0) * ux + (p.1 - c.1) * uy) / gap * 10, (-(p.0 - c.0) * uy + (p.1 - c.1) * ux) / gap * 10, s > 0 ? sx / s / Double(Self.w) : 0.5, s > 0 ? sy / s / Double(Self.h) : 0.5, tall / gap * 5]
        }
        let n = middle(points(nose)), m = middle(points(lips)), c = ((centres[0].0 + centres[1].0) / 2, (centres[0].1 + centres[1].1) / 2)
        func turn(_ p: (Double, Double)) -> (Double, Double) { (((p.0 - c.0) * ux + (p.1 - c.1) * uy) / gap, (-(p.0 - c.0) * uy + (p.1 - c.1) * ux) / gap) }
        // the middle of the face, from the eyes to the mouth: the nose slides across it when the head turns
        let step: Double = gap * 1.5 / 24; var front: [Float] = Self.crop(grey, c, ux, uy, step: step, w: 24, h: 18, left: -11.5 * step, top: gap * 0.12)
        front = Self.even(front)
        shape += [turn(n).0 * 2, turn(n).1 * 2, turn(m).0 * 2, turn(m).1]
        return EyeSample(patch: patch, face: front, shape: shape, open: open, faceWidth: gap / size.width, head: Head(x: -(c.0 - size.width / 2) / gap * 6.3, y: (c.1 - size.height / 2) / gap * 6.3, gap: gap / size.width, ux: ux, uy: uy))
    }
}

/// Tells a deliberate long blink from an ordinary one.
public struct Blink { var usual: Double, shut: Double?, opened: Double?; public private(set) var closed = false, length = 0.0
    public init(usual: Double) { self.usual = usual }
    /// True once, when the eyes open again after being shut for 0.4 to 1.6 seconds. One odd picture in between does not end a blink; the eyes must be open in two.
    public mutating func add(_ open: Double, _ t: Double) -> Bool {
        if open < usual * (shut == nil ? 0.53 : 0.57) { if shut == nil { shut = t }; opened = nil; closed = true; return false }
        guard let s = shut else { closed = false; return false }; guard let first = opened else { opened = t; return false }
        shut = nil; opened = nil; closed = false; length = first - s; return (0.4...1.6).contains(length)
    }
}

/// Learns what this person's shut eyes look like. Apple's eye outline hardly changes when the eyes shut, so the picture itself is compared with remembered ones.
public struct Lids { private var opens: [[Float]], shuts: [[Float]]
    /// Below this the eyes count as shut: half way between this person's own open and shut eyes, each picture compared with the others.
    public private(set) var level = 0.53
    public init?(open: [EyeSample], shut: [EyeSample]) { guard open.count > 20, shut.count > 8 else { return nil }; let step = max(1, open.count / 160); opens = stride(from: 0, to: open.count, by: step).map { open[$0].patch }; shuts = shut.prefix(60).map(\.patch)
        func score(_ p: [Float], _ mine: Bool) -> Double { let a = near(p, opens, skip: mine), b = near(p, shuts, skip: !mine); return b / max(a + b, 1e-6) }
        let o = opens.map { score($0, true) }.sorted(), s = shuts.map { score($0, false) }.sorted(); level = min(max((o[o.count / 20] + s[s.count * 9 / 10]) / 2, 0.5), 0.68) }
    private func near(_ p: [Float], _ all: [[Float]], skip: Bool = false) -> Double { let d = all.map { q -> Float in var f: Float = 0; vDSP_distancesq(p, 1, q, 1, &f, vDSP_Length(p.count)); return f }.sorted().dropFirst(skip ? 1 : 0).prefix(3); return Double(d.reduce(0, +) / Float(d.count)) }
    /// Near 1 when open, near 0 when shut, 0.5 when it could be either.
    public func open(_ e: EyeSample) -> Double { let a = near(e.patch, opens), b = near(e.patch, shuts); return b / max(a + b, 1e-6) }
}
