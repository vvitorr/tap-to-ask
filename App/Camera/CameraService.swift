import AVFoundation

enum CameraAccess: Equatable {
    case granted, denied, undetermined

    static func from(_ s: AVAuthorizationStatus) -> CameraAccess {
        switch s {
        case .authorized: .granted
        case .denied, .restricted: .denied
        case .notDetermined: .undetermined
        @unknown default: .denied
        }
    }
}

final class CameraService: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    let frames: AsyncStream<CVPixelBuffer>
    private let continuation: AsyncStream<CVPixelBuffer>.Continuation
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "camera.frames")
    private var configured = false

    override init() {
        (frames, continuation) = AsyncStream.makeStream(of: CVPixelBuffer.self, bufferingPolicy: .bufferingNewest(1))
        super.init()
    }

    func start() async -> CameraAccess {
        var status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
            status = AVCaptureDevice.authorizationStatus(for: .video)
        }
        let access = CameraAccess.from(status)
        guard access == .granted, configure() else { return access == .granted ? .denied : access }
        queue.async { [session] in if !session.isRunning { session.startRunning() } }
        return .granted
    }

    func stop() {
        queue.async { [session] in if session.isRunning { session.stopRunning() } }
    }

    /// Rotates delivered buffers to the given UI orientation angle (degrees).
    func setRotation(_ angle: CGFloat) {
        guard let c = output.connection(with: .video), c.isVideoRotationAngleSupported(angle) else { return }
        c.videoRotationAngle = angle
    }

    private func configure() -> Bool {
        if configured { return true }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1280x720
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        // Portrait by default; the view updates it via setRotation on orientation changes.
        setRotation(90)
        configured = true
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) { continuation.yield(buffer) }
    }
}
