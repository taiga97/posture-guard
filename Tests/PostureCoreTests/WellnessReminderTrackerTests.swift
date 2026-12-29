import Foundation
import PostureCore
import XCTest

final class WellnessReminderTrackerTests: XCTestCase {
    private let baseTime = Date(timeIntervalSince1970: 1_700_000_000)

    func testSedentaryReminderTriggersSnoozesAndResetsAfterAway() {
        var tracker = WellnessReminderTracker()
        let settings = PostureSettings(
            detectSedentary: true,
            sedentaryMinutes: 20,
            detectEyeBreak: false
        )

        var now = baseTime
        var triggered = false
        for _ in 0..<600 {
            now = now.addingTimeInterval(2.0)
            let progress = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: settings, now: now)
            if progress.didTriggerNewReminder {
                triggered = true
                XCTAssertEqual(progress.activeReminder?.kind, .sedentary)
                XCTAssertEqual(progress.activeReminder?.elapsedWorkMinutes, 20)
                break
            }
        }
        XCTAssertTrue(triggered)

        // After 15s display duration, banner dismisses and snoozes for 10 min
        for _ in 0..<8 {
            now = now.addingTimeInterval(2.0)
            _ = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: settings, now: now)
        }
        let afterDisplay = tracker.update(isPresent: true, deltaSeconds: 1.0, settings: settings, now: now.addingTimeInterval(1.0))
        XCTAssertNil(afterDisplay.activeReminder)

        // Brief 10s away does NOT reset seatedSeconds
        let beforeAway = afterDisplay.seatedSeconds
        for _ in 0..<5 {
            now = now.addingTimeInterval(2.0)
            _ = tracker.update(isPresent: false, deltaSeconds: 2.0, settings: settings, now: now)
        }
        let afterShortAway = tracker.update(isPresent: true, deltaSeconds: 0.0, settings: settings, now: now)
        XCTAssertEqual(afterShortAway.seatedSeconds, beforeAway, accuracy: 0.001)

        // Full 60s away resets seatedSeconds
        for _ in 0..<30 {
            now = now.addingTimeInterval(2.0)
            _ = tracker.update(isPresent: false, deltaSeconds: 2.0, settings: settings, now: now)
        }
        let afterLongAway = tracker.update(isPresent: true, deltaSeconds: 0.0, settings: settings, now: now)
        XCTAssertEqual(afterLongAway.seatedSeconds, 0.0, accuracy: 0.001)
    }

    func testEyeBreakReminderTriggersCountsDownAndResets() {
        var tracker = WellnessReminderTracker()
        let settings = PostureSettings(
            detectSedentary: false,
            detectEyeBreak: true,
            eyeBreakMinutes: 15
        )

        var now = baseTime
        var progress = WellnessProgress.initial
        for _ in 0..<450 {
            now = now.addingTimeInterval(2.0)
            progress = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: settings, now: now)
            if progress.didTriggerNewReminder {
                break
            }
        }
        XCTAssertEqual(progress.activeReminder?.kind, .eyeBreak)
        XCTAssertEqual(progress.remainingReminderSeconds, 20.0, accuracy: 0.001)

        // Halfway through 20s rest countdown
        now = now.addingTimeInterval(10.0)
        let mid = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: settings, now: now)
        XCTAssertEqual(mid.activeReminder?.kind, .eyeBreak)
        XCTAssertEqual(mid.remainingReminderSeconds, 10.0, accuracy: 0.001)

        // Completing 20s rest dismisses reminder and resets eyeWorkSeconds
        now = now.addingTimeInterval(10.0)
        let done = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: settings, now: now)
        XCTAssertNil(done.activeReminder)
        XCTAssertEqual(done.eyeWorkSeconds, 2.0, accuracy: 0.001)
    }

    func testIdleGapAndDisablingToggles() {
        var tracker = WellnessReminderTracker()
        let enabled = PostureSettings(detectSedentary: true, sedentaryMinutes: 45, detectEyeBreak: true, eyeBreakMinutes: 20)

        var now = baseTime
        for _ in 0..<30 {
            now = now.addingTimeInterval(2.0)
            _ = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: enabled, now: now)
        }

        // 25s idle gap resets eyeWorkSeconds only (>=20s, <60s)
        tracker.recordIdleGap(seconds: 25.0)
        let afterShortIdle = tracker.update(isPresent: true, deltaSeconds: 0.0, settings: enabled, now: now)
        XCTAssertEqual(afterShortIdle.eyeWorkSeconds, 0.0, accuracy: 0.001)
        XCTAssertEqual(afterShortIdle.seatedSeconds, 60.0, accuracy: 0.001)

        // 90s idle gap resets both
        tracker.recordIdleGap(seconds: 90.0)
        let afterLongIdle = tracker.update(isPresent: true, deltaSeconds: 0.0, settings: enabled, now: now)
        XCTAssertEqual(afterLongIdle.eyeWorkSeconds, 0.0, accuracy: 0.001)
        XCTAssertEqual(afterLongIdle.seatedSeconds, 0.0, accuracy: 0.001)

        // Disabling clears timers
        _ = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: enabled, now: now)
        let disabled = PostureSettings(detectSedentary: false, detectEyeBreak: false)
        let afterDisable = tracker.update(isPresent: true, deltaSeconds: 2.0, settings: disabled, now: now)
        XCTAssertEqual(afterDisable.seatedSeconds, 0.0, accuracy: 0.001)
        XCTAssertEqual(afterDisable.eyeWorkSeconds, 0.0, accuracy: 0.001)
        XCTAssertNil(afterDisable.activeReminder)
    }
}
