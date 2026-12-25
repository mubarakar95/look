import SwiftUI
import MetalKit
import GazeCore

/// The word "Look" in 3D, with two living eyes in it. The drawing code is the page's own (tools/metal.py), run by the Mac's graphics chip.
struct EyesScene { var size = CGSize(width: 580, height: 260), centre = CGPoint(x: 290, y: 130), unit = 57.0, lid = 0.0, pupil = 0.36, roll = 0.0, yaw = 0.0, orb = 0.0, look = SIMD3<Double>(0, 0, 8), away = 0.0
    static func unit(_ z: CGSize) -> Double { min(z.width / 10.1, z.height / 4.5) } }

final class EyesPen {
    static let shared = EyesPen(); let device: MTLDevice, queue: MTLCommandQueue, pipe: MTLRenderPipelineState
    private init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let l = try? d.makeLibrary(source: eyesShader, options: nil) else { return nil }
        let p = MTLRenderPipelineDescriptor(); p.vertexFunction = l.makeFunction(name: "corner"); p.fragmentFunction = l.makeFunction(name: "eyes"); p.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let s = try? d.makeRenderPipelineState(descriptor: p) else { return nil }; device = d; queue = q; pipe = s }
    func draw(_ s: EyesScene, _ k: Double, _ pass: MTLRenderPassDescriptor, _ b: MTLCommandBuffer) {
        guard let e = b.makeRenderCommandEncoder(descriptor: pass) else { return }
        var v: [Float] = [s.size.width * k, s.size.height * k, s.centre.x * k, s.centre.y * k, s.unit * k, s.lid, 0, s.pupil, s.away, s.roll, s.yaw, 1, s.orb, s.look.x, s.look.y, s.look.z].map { Float($0) }
        e.setRenderPipelineState(pipe); e.setFragmentBytes(&v, length: v.count * 4, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding() }
    /// One still picture, for the drawing test.
    func picture(_ s: EyesScene, _ k: Double) -> CGImage? {
        let w = Int(s.size.width * k), h = Int(s.size.height * k), t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false); t.usage = .renderTarget; t.storageMode = .shared
        guard let x = device.makeTexture(descriptor: t), let b = queue.makeCommandBuffer() else { return nil }; let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = x; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
        draw(s, k, p, b); b.commit(); b.waitUntilCompleted(); var d = [UInt8](repeating: 0, count: w * h * 4); x.getBytes(&d, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return CGContext(data: &d, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage() }
}

/// The eyes follow the mouse. When it rests and the camera sees you, they look at you, and once Look knows your eyes they blink when you do.
final class EyesNSView: MTKView, MTKViewDelegate {
    weak var brain: Brain?; private var s = EyesScene(), aim = SIMD3<Double>(0, 0, 8), last = CACurrentMediaTime(), mouse = CGPoint.zero, moved = -9.0, blinkAt = CACurrentMediaTime() + 1.5, lid = 1.0
    init(_ b: Brain) { brain = b; super.init(frame: .zero, device: EyesPen.shared?.device); colorPixelFormat = .bgra8Unorm; colorspace = CGColorSpace(name: CGColorSpace.sRGB); preferredFramesPerSecond = 60; delegate = self; setAccessibilityElement(true); setAccessibilityRole(.image); setAccessibilityLabel("Look") }
    required init(coder: NSCoder) { fatalError() }
    func mtkView(_ v: MTKView, drawableSizeWillChange z: CGSize) {}
    func draw(in v: MTKView) {
        guard let pen = EyesPen.shared, let w = window, w.occlusionState.contains(.visible), let p = currentRenderPassDescriptor, let d = currentDrawable, let c = pen.queue.makeCommandBuffer() else { return }
        let t = CACurrentMediaTime(), dt = min(0.1, t - last), calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion; last = t; s.size = bounds.size; s.unit = EyesScene.unit(bounds.size); s.centre = CGPoint(x: bounds.midX - 0.235 * s.unit, y: bounds.height * 0.52)
        let m = NSEvent.mouseLocation; if hypot(m.x - mouse.x, m.y - mouse.y) > 2 { mouse = m; moved = t }
        let q = convert(w.convertPoint(fromScreen: m), from: nil), at = SIMD3((q.x - s.centre.x) / s.unit, (q.y - (bounds.height - s.centre.y)) / s.unit, 2.4), b = brain, seen = b?.faceSeen == true, busy = t - moved < 2.5
        let to = busy ? SIMD3(min(14, max(-14, at.x)), min(9, max(-14, at.y)), at.z) : seen ? SIMD3((b?.nose.x ?? 0) * 0.22, -(b?.nose.y ?? 0) * 0.22 + 0.5, 7) : SIMD3(3.5 * sin((t / 2.3).rounded(.down) * 2.4), -1.2 + 1.4 * cos((t / 2.3).rounded(.down) * 4.1), 4)
        aim += (to - aim) * (calm && !busy && !seen ? 0 : 1 - exp(-dt * 10)); s.look = aim
        if t > blinkAt + 3.4 + 2 * abs(sin(blinkAt * 7)) { blinkAt = t }; let x = (t - blinkAt) / 0.11, own = x > 0 && x < 2 ? 1 - abs(x - 1) : 0.0, yours = seen && b?.lids != nil ? b!.openNow : 1
        let want = b?.lids != nil && seen ? (yours < (b?.lids?.level ?? 0.5) ? 1 : 0) : b?.step == .start ? max(own, t - moved > 8 ? 0.32 : 0.1) : own; lid += ((calm ? 0 : want) - lid) * min(1, dt * (want > lid ? 34 : 18)); s.lid = lid; s.pupil = 0.35 + 0.025 * sin(t * 0.7)
        pen.draw(s, Double(drawableSize.width / max(1, bounds.width)), p, c); c.present(d); c.commit() }
}
struct EyesView: NSViewRepresentable { let b: Brain
    static let still = CommandLine.arguments.contains("--draw")
    func makeNSView(context: Context) -> EyesNSView { EyesNSView(b) }
    func updateNSView(_ v: EyesNSView, context: Context) { v.isPaused = b.step == .learning || b.step == .running } }
