import Foundation
import PostureCore
import XCTest

final class SettingsTests: XCTestCase {
    func testPostureSettingsCodableRoundTripWithAlertOptions() throws {
        let original = PostureSettings(
            sensitivity: .high,
            graceSeconds: 6.0,
            detectForwardLean: true,
            detectSlouching: false,
            detectTilt: true,
            selectedCameraID: "camera-1",
            alertPosition: .center,
            alertSize: .extraLarge,
            alertStyle: .screenGlow,
            alertColor: .purple,
            alertSoundEnabled: true
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(PostureSettings.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testPostureSettingsBackwardCompatibleDecode() throws {
        let legacyJSON = """
        {
          "sensitivity": "low",
          "graceSeconds": 7,
          "detectForwardLean": true,
          "detectSlouching": true,
          "detectTilt": false,
          "selectedCameraID": "builtin"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(PostureSettings.self, from: legacyJSON)
        XCTAssertEqual(decoded.sensitivity, .low)
        XCTAssertEqual(decoded.graceSeconds, 7.0)
        XCTAssertTrue(decoded.detectForwardLean)
        XCTAssertTrue(decoded.detectSlouching)
        XCTAssertFalse(decoded.detectTilt)
        XCTAssertEqual(decoded.selectedCameraID, "builtin")
        // New alert fields fall back to defaults
        XCTAssertEqual(decoded.alertPosition, .topCenter)
        XCTAssertEqual(decoded.alertSize, .standard)
        XCTAssertEqual(decoded.alertStyle, .subtle)
        XCTAssertEqual(decoded.alertColor, .red)
        XCTAssertFalse(decoded.alertSoundEnabled)
    }
}
