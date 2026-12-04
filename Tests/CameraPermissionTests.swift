import AVFoundation
import XCTest
@testable import VisualAssistant

final class CameraPermissionTests: XCTestCase {
    func test_denied_and_restricted_map_to_denied() {
        XCTAssertEqual(CameraAccess.from(.denied), .denied)
        XCTAssertEqual(CameraAccess.from(.restricted), .denied)
    }

    func test_notDetermined_maps_to_undetermined() {
        XCTAssertEqual(CameraAccess.from(.notDetermined), .undetermined)
    }

    func test_authorized_maps_to_granted() {
        XCTAssertEqual(CameraAccess.from(.authorized), .granted)
    }
}
