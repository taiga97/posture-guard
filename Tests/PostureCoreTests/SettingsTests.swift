import Foundation
import PostureCore
import XCTest

final class SettingsTests: XCTestCase {
    func testPostureSettingsCodableRoundTripWithAlertOptions() throws {
        var original = PostureSettings(
            sensitivity: .high,
            toleranceMultiplier: 2.15,
            graceSeconds: 6.0,
            detectForwardLean: true,
            detectSlouching: false,
            detectTilt: true,
            detectChinRest: false,
            detectSedentary: true,
            sedentaryMinutes: 60,
            detectEyeBreak: true,
            eyeBreakMinutes: 30,
            ignoreWhileMoving: false,
            ignoreWhileLookingSideways: false,
            selectedCameraID: "camera-1",
            alertPosition: .center,
            alertSize: .extraLarge,
            alertStyle: .screenGlow,
            alertColor: .purple,
            alertSoundEnabled: true,
            quickPauseMinutes: 15,
            showInDock: false
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(PostureSettings.self, from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.toleranceMultiplier, 2.15, accuracy: 0.001)
        XCTAssertEqual(decoded.clampedQuickPauseMinutes, 15)
        XCTAssertFalse(decoded.showInDock)

        original.applySensitivityPreset(.relaxed)
        XCTAssertEqual(original.sensitivity, .relaxed)
        XCTAssertEqual(original.toleranceMultiplier, 1.80, accuracy: 0.001)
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
        XCTAssertEqual(decoded.toleranceMultiplier, SensitivityPreset.low.multiplier, accuracy: 0.001)
        XCTAssertEqual(decoded.graceSeconds, 7.0)
        XCTAssertTrue(decoded.detectForwardLean)
        XCTAssertTrue(decoded.detectSlouching)
        XCTAssertFalse(decoded.detectTilt)
        XCTAssertTrue(decoded.detectChinRest)
        XCTAssertTrue(decoded.detectSedentary)
        XCTAssertEqual(decoded.sedentaryMinutes, 90)
        XCTAssertTrue(decoded.detectEyeBreak)
        XCTAssertEqual(decoded.eyeBreakMinutes, 20)
        XCTAssertTrue(decoded.ignoreWhileMoving)
        XCTAssertTrue(decoded.ignoreWhileLookingSideways)
        XCTAssertEqual(decoded.selectedCameraID, "builtin")
        // New alert fields fall back to defaults
        XCTAssertEqual(decoded.alertPosition, .topCenter)
        XCTAssertEqual(decoded.alertSize, .standard)
        XCTAssertEqual(decoded.alertStyle, .screenGlow)
        XCTAssertEqual(decoded.alertColor, .red)
        XCTAssertFalse(decoded.alertSoundEnabled)
        XCTAssertEqual(decoded.quickPauseMinutes, 10)
        XCTAssertTrue(decoded.showInDock)
    }

    func testAdjustToleranceStepsAndClampsCleanly() {
        var settings = PostureSettings(sensitivity: .medium)
        XCTAssertEqual(settings.toleranceMultiplier, 1.00, accuracy: 0.0001)

        settings.adjustTolerance(by: PostureSettings.quickToleranceStep)
        XCTAssertEqual(settings.toleranceMultiplier, 1.15, accuracy: 0.0001)

        settings.adjustTolerance(by: -PostureSettings.quickToleranceStep)
        XCTAssertEqual(settings.toleranceMultiplier, 1.00, accuracy: 0.0001)

        // Clamp upper bound at 2.50
        for _ in 0..<20 {
            settings.adjustTolerance(by: PostureSettings.quickToleranceStep)
        }
        XCTAssertEqual(settings.toleranceMultiplier, 2.50, accuracy: 0.0001)

        // Clamp lower bound at 0.60
        for _ in 0..<30 {
            settings.adjustTolerance(by: -PostureSettings.quickToleranceStep)
        }
        XCTAssertEqual(settings.toleranceMultiplier, 0.60, accuracy: 0.0001)
    }
}
