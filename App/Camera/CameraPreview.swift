import AVFoundation
import SwiftUI

struct CameraPreview: UIViewRepresentable {
    let service: CameraService

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = service.session
        v.previewLayer.videoGravity = .resizeAspectFill
        v.onRotation = { service.setRotation($0) }
        return v
    }

    // Runs again once start() has configured the session, when the connections exist.
    func updateUIView(_ uiView: PreviewView, context: Context) { uiView.applyRotation() }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var onRotation: ((CGFloat) -> Void)?

        override func layoutSubviews() {
            super.layoutSubviews()
            applyRotation()
        }

        func applyRotation() {
            let angle: CGFloat
            switch window?.windowScene?.interfaceOrientation {
            case .landscapeLeft: angle = 180
            case .landscapeRight: angle = 0
            case .portraitUpsideDown: angle = 270
            default: angle = 90
            }
            previewLayer.connection?.videoRotationAngle = angle
            onRotation?(angle)
        }
    }
}
