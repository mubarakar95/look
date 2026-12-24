import AVFoundation
import GazeCore

/// Reads the built-in camera. Each picture is measured and thrown away at once.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession(), queue = DispatchQueue(label: "camera", qos: .userInteractive), reader = EyeReader()
    var onEyes: ((EyeSample?, Double) -> Void)?; private var ready = false
    func start(_ done: @escaping (String?) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { yes in self.queue.async {
            guard yes else { return DispatchQueue.main.async { done("Camera access is off. Turn it on in System Settings, Privacy & Security, Camera.") } }
            if !self.ready {
                guard let c = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified) ?? AVCaptureDevice.default(for: .video), let i = try? AVCaptureDeviceInput(device: c), self.session.canAddInput(i) else { return DispatchQueue.main.async { done("No camera was found.") } }
                self.session.beginConfiguration(); self.session.sessionPreset = .hd1280x720; self.session.addInput(i); let o = AVCaptureVideoDataOutput(); o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]; o.alwaysDiscardsLateVideoFrames = true; o.setSampleBufferDelegate(self, queue: self.queue); self.session.addOutput(o); self.session.commitConfiguration(); self.ready = true
            }
            if !self.session.isRunning { self.session.startRunning() }; DispatchQueue.main.async { done(nil) } } }
    }
    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }
    func captureOutput(_ o: AVCaptureOutput, didOutput s: CMSampleBuffer, from c: AVCaptureConnection) {
        guard let b = CMSampleBufferGetImageBuffer(s) else { return }; CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let p = CVPixelBufferGetBaseAddressOfPlane(b, 0) else { return }
        let e = reader.read(b, Grey(base: p.assumingMemoryBound(to: UInt8.self), width: CVPixelBufferGetWidthOfPlane(b, 0), height: CVPixelBufferGetHeightOfPlane(b, 0), rowBytes: CVPixelBufferGetBytesPerRowOfPlane(b, 0))), t = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(s)); DispatchQueue.main.async { self.onEyes?(e, t) }
    }
}
