import AVFoundation

public enum CameraAccess: Equatable, Sendable {
    case granted, denied, undetermined

    public static func from(_ s: AVAuthorizationStatus) -> CameraAccess {
        switch s {
        case .authorized: .granted
        case .denied, .restricted: .denied
        case .notDetermined: .undetermined
        @unknown default: .denied
        }
    }
}
