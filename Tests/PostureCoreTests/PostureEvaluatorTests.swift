import Foundation
import PostureCore
import XCTest

final class PostureEvaluatorTests: XCTestCase {
    private let baseTime = Date(timeIntervalSince1970: 1_700_000_000)

    private var defaultBaseline: PostureBaseline {
        PostureBaseline(
            faceScale: 0.20,
            faceCenterY: 0.60,
            facePitchDeg: 0.0,
            faceRollDeg: 0.0,
            headToShoulderRatio: 0.80,
            shoulderTiltDeg: 0.0,
            calibratedAt: baseTime,
            sampleCount: 5
        )
    }

    private func makeObs(
        offset: TimeInterval,
        faceScale: Double? = 0.20,
        faceCenterY: Double? = 0.60,
        facePitchDeg: Double? = 0.0,
        faceRollDeg: Double? = 0.0,
        faceYawDeg: Double? = 0.0,
        shoulderWidth: Double? = 0.35,
        shoulderTiltDeg: Double? = 0.0,
        headToShoulderRatio: Double? = 0.80
    ) -> PostureObservation {
        let faceBox = (faceScale != nil && faceCenterY != nil)
            ? NormalizedRect(x: 0.4, y: faceCenterY! - faceScale! * 0.5, width: faceScale!, height: faceScale!)
            : nil
        return PostureObservation(
            timestamp: baseTime.addingTimeInterval(offset),
            faceBox: faceBox,
            faceScale: faceScale,
            faceCenterY: faceCenterY,
            faceRollDeg: faceRollDeg,
            facePitchDeg: facePitchDeg,
            faceYawDeg: faceYawDeg,
            shoulderMidY: shoulderWidth != nil ? 0.32 : nil,
            shoulderWidth: shoulderWidth,
            shoulderTiltDeg: shoulderTiltDeg,
            headToShoulderRatio: headToShoulderRatio
        )
    }

    func testGoodPostureStaysGood() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 4.0)

        for step in 0..<10 {
            let result = evaluator.evaluate(
                observation: makeObs(offset: Double(step) * 0.5, faceScale: 0.21, faceCenterY: 0.59),
                baseline: defaultBaseline,
                settings: settings,
                isPaused: false
            )
            XCTAssertEqual(result.status, .good)
            XCTAssertFalse(result.didTriggerNewAlert)
        }
    }

    func testForwardLeanViaFaceScaleAndGracePeriod() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 4.0)

        // 25% larger face -> forward lean score > 1.0
        let r0 = evaluator.evaluate(
            observation: makeObs(offset: 0, faceScale: 0.25),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(r0.status, .warning(issues: [.leaningForward], elapsed: 0))
        XCTAssertFalse(r0.didTriggerNewAlert)

        let r2 = evaluator.evaluate(
            observation: makeObs(offset: 2.0, faceScale: 0.25),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(r2.status, .warning(issues: [.leaningForward], elapsed: 2.0))
        XCTAssertFalse(r2.didTriggerNewAlert)

        let r4 = evaluator.evaluate(
            observation: makeObs(offset: 4.0, faceScale: 0.25),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(r4.status, .alert(issues: [.leaningForward], elapsed: 4.0))
        XCTAssertTrue(r4.didTriggerNewAlert)

        // Subsequent tick in alert should not re-trigger didTriggerNewAlert
        let r5 = evaluator.evaluate(
            observation: makeObs(offset: 5.0, faceScale: 0.25),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(r5.status, .alert(issues: [.leaningForward], elapsed: 5.0))
        XCTAssertFalse(r5.didTriggerNewAlert)
    }

    func testForwardLeanViaPitch() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 3.0)

        let r0 = evaluator.evaluate(
            observation: makeObs(offset: 0, facePitchDeg: 18.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(r0.status.activeIssues, [.leaningForward])
        XCTAssertGreaterThanOrEqual(r0.breakdown.forwardLeanScore, 1.0)
    }

    func testSlouchingViaFaceDropAndHeadShoulderRatio() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 3.0)

        // Normalized drop = (0.60 - 0.51) / 0.20 = 0.45 >= 0.35
        let dropResult = evaluator.evaluate(
            observation: makeObs(offset: 0, faceCenterY: 0.51),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(dropResult.status.activeIssues, [.slouching])
        XCTAssertGreaterThanOrEqual(dropResult.breakdown.slouchScore, 1.0)

        evaluator.reset()

        // Ratio drop = 0.80 - 0.62 = 0.18 >= 0.14
        let ratioResult = evaluator.evaluate(
            observation: makeObs(offset: 1, headToShoulderRatio: 0.62),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(ratioResult.status.activeIssues, [.slouching])
        XCTAssertGreaterThanOrEqual(ratioResult.breakdown.slouchScore, 1.0)
    }

    func testTiltViaRollAndShoulderTilt() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 3.0)

        let rollResult = evaluator.evaluate(
            observation: makeObs(offset: 0, faceRollDeg: -15.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(rollResult.status.activeIssues, [.tilted])

        evaluator.reset()

        let shoulderResult = evaluator.evaluate(
            observation: makeObs(offset: 1, shoulderTiltDeg: 13.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(shoulderResult.status.activeIssues, [.tilted])
    }

    func testHysteresisAndRecoveryHold() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0, recoveryScoreThreshold: 0.80, recoveryHoldSeconds: 0.8)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 2.0)

        _ = evaluator.evaluate(observation: makeObs(offset: 0, faceScale: 0.25), baseline: defaultBaseline, settings: settings, isPaused: false)
        let alert = evaluator.evaluate(observation: makeObs(offset: 2.0, faceScale: 0.25), baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertTrue(alert.status.isAlert)

        // Score = (1.162 - 1.0) / 0.18 = 0.90 (within hysteresis band 0.80...1.0) -> stays alert
        let marginal = evaluator.evaluate(observation: makeObs(offset: 3.0, faceScale: 0.2324), baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertTrue(marginal.status.isAlert)

        // Drop well below 0.80, hold less than 0.8s -> still alert
        let recovering = evaluator.evaluate(observation: makeObs(offset: 3.2, faceScale: 0.20), baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertTrue(recovering.status.isAlert)

        // After 0.8s held below 0.80 -> clears to .good
        let recovered = evaluator.evaluate(observation: makeObs(offset: 4.1, faceScale: 0.20), baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertEqual(recovered.status, .good)
    }

    func testSensitivityPresets() {
        var lowEval = PostureEvaluator(emaAlpha: 1.0)
        var highEval = PostureEvaluator(emaAlpha: 1.0)

        // 15% face enlargement: threshold is 1.234 (low) vs 1.135 (high)
        let obs = makeObs(offset: 0, faceScale: 0.23)

        let lowRes = lowEval.evaluate(
            observation: obs,
            baseline: defaultBaseline,
            settings: PostureSettings(sensitivity: .low),
            isPaused: false
        )
        let highRes = highEval.evaluate(
            observation: obs,
            baseline: defaultBaseline,
            settings: PostureSettings(sensitivity: .high),
            isPaused: false
        )

        XCTAssertEqual(lowRes.status, .good)
        XCTAssertEqual(highRes.status.activeIssues, [.leaningForward])
    }

    func testRelaxedAndCustomToleranceAllowsModerateShift() {
        var relaxedEval = PostureEvaluator(emaAlpha: 1.0)
        // Moderate forward shift (+25% face scale) and slight drop
        let moderateShift = makeObs(offset: 0, faceScale: 0.25, faceCenterY: 0.51)

        // Relaxed preset (1.80x): forward threshold = 1.324, drop threshold = 0.63 -> stays .good
        let relaxedRes = relaxedEval.evaluate(
            observation: moderateShift,
            baseline: defaultBaseline,
            settings: PostureSettings(sensitivity: .relaxed),
            isPaused: false
        )
        XCTAssertEqual(relaxedRes.status, .good)

        // Deep forward lean (+50% face scale): exceeds relaxed threshold (1.324) -> still detected!
        let deepLean = makeObs(offset: 1, faceScale: 0.30, faceCenterY: 0.55)
        let deepRes = relaxedEval.evaluate(
            observation: deepLean,
            baseline: defaultBaseline,
            settings: PostureSettings(sensitivity: .relaxed),
            isPaused: false
        )
        XCTAssertEqual(deepRes.status.activeIssues, [.leaningForward])

        // Custom fine-tuned toleranceMultiplier (2.20x): forward threshold = 1.396
        var customEval = PostureEvaluator(emaAlpha: 1.0)
        let customRes = customEval.evaluate(
            observation: makeObs(offset: 0, faceScale: 0.27),
            baseline: defaultBaseline,
            settings: PostureSettings(sensitivity: .medium, toleranceMultiplier: 2.20),
            isPaused: false
        )
        XCTAssertEqual(customRes.status, .good)
    }

    func testLookingSidewaysExcludedWhenEnabled() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(
            sensitivity: .medium,
            graceSeconds: 2.0,
            ignoreWhileLookingSideways: true
        )

        // Active alert on straight-ahead forward lean
        _ = evaluator.evaluate(
            observation: makeObs(offset: 0, faceScale: 0.25, faceYawDeg: 0.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        let alert = evaluator.evaluate(
            observation: makeObs(offset: 2.1, faceScale: 0.25, faceYawDeg: 0.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertTrue(alert.status.isAlert)

        // Turning sideways (>= 28 deg) excludes and clears alert
        let sideways = evaluator.evaluate(
            observation: makeObs(offset: 2.5, faceScale: 0.30, facePitchDeg: 25.0, faceRollDeg: 25.0, faceYawDeg: 35.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(sideways.status, .lookingSideways)
        XCTAssertEqual(sideways.breakdown, .zero)
        XCTAssertFalse(sideways.didTriggerNewAlert)

        // Returning to front resumes normal evaluation
        let backFront = evaluator.evaluate(
            observation: makeObs(offset: 3.0, faceScale: 0.20, faceYawDeg: 0.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(backFront.status, .good)
    }

    func testLookingSidewaysEvaluatedWhenDisabled() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(
            sensitivity: .medium,
            graceSeconds: 2.0,
            ignoreWhileLookingSideways: false
        )

        let r0 = evaluator.evaluate(
            observation: makeObs(offset: 0, faceScale: 0.244, faceYawDeg: 35.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(r0.status.activeIssues, [.leaningForward])
        XCTAssertGreaterThanOrEqual(r0.breakdown.forwardLeanScore, 1.0)

        let r1 = evaluator.evaluate(
            observation: makeObs(offset: 2.1, faceScale: 0.244, faceYawDeg: 35.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertTrue(r1.status.isAlert)
        XCTAssertTrue(r1.didTriggerNewAlert)
    }

    func testDisabledDetectionCategoriesAreIgnored() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(
            sensitivity: .medium,
            graceSeconds: 3.0,
            detectForwardLean: false,
            detectSlouching: false,
            detectTilt: false
        )

        let result = evaluator.evaluate(
            observation: makeObs(offset: 0, faceScale: 0.30, faceCenterY: 0.40, faceRollDeg: 25.0),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(result.status, .good)
        XCTAssertEqual(result.breakdown, .zero)
    }

    func testAwayDetectionClearsAlertAndRecovers() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0, awayThresholdSeconds: 3.0)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 2.0)

        _ = evaluator.evaluate(observation: makeObs(offset: 0, faceScale: 0.25), baseline: defaultBaseline, settings: settings, isPaused: false)
        let alert = evaluator.evaluate(observation: makeObs(offset: 2.0, faceScale: 0.25), baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertTrue(alert.status.isAlert)

        let emptyObs1 = makeObs(offset: 3.0, faceScale: nil, faceCenterY: nil, shoulderWidth: nil)
        let emptyObs2 = makeObs(offset: 6.1, faceScale: nil, faceCenterY: nil, shoulderWidth: nil)

        // First missing frame starts away timer; does not immediately jump to away
        let pendingAway = evaluator.evaluate(observation: emptyObs1, baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertTrue(pendingAway.status.isAlert)

        let awayResult = evaluator.evaluate(observation: emptyObs2, baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertEqual(awayResult.status, .away)

        // Returning with good posture resumes cleanly as .good
        let returned = evaluator.evaluate(observation: makeObs(offset: 7.0), baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertEqual(returned.status, .good)
    }

    func testPausedAndUncalibratedStates() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings()

        let uncal = evaluator.evaluate(observation: makeObs(offset: 0), baseline: nil, settings: settings, isPaused: false)
        XCTAssertEqual(uncal.status, .uncalibrated)

        let paused = evaluator.evaluate(observation: makeObs(offset: 1), baseline: defaultBaseline, settings: settings, isPaused: true)
        XCTAssertEqual(paused.status, .paused)
    }

    func testChinRestDetectionViaWristNearFace() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0, recoveryScoreThreshold: 0.80, recoveryHoldSeconds: 0.8)
        let settings = PostureSettings(sensitivity: .medium, graceSeconds: 2.0, detectChinRest: true)

        // Face box is centered at x=0.5, y=0.6 (size 0.2x0.2), chin anchor around (0.5, 0.53)
        let wristNearChin = NormalizedPoint(x: 0.52, y: 0.52)
        let obsWithHand = PostureObservation(
            timestamp: baseTime,
            faceBox: NormalizedRect(x: 0.4, y: 0.5, width: 0.2, height: 0.2),
            faceScale: 0.20,
            faceCenterY: 0.60,
            faceRollDeg: 0.0,
            facePitchDeg: 0.0,
            faceYawDeg: 0.0,
            leftWrist: wristNearChin
        )
        let r0 = evaluator.evaluate(observation: obsWithHand, baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertEqual(r0.status.activeIssues, [.chinRest])
        XCTAssertGreaterThanOrEqual(r0.breakdown.chinRestScore, 1.0)

        let obsWithHand2 = PostureObservation(
            timestamp: baseTime.addingTimeInterval(2.1),
            faceBox: NormalizedRect(x: 0.4, y: 0.5, width: 0.2, height: 0.2),
            faceScale: 0.20,
            faceCenterY: 0.60,
            leftWrist: wristNearChin
        )
        let alert = evaluator.evaluate(observation: obsWithHand2, baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertEqual(alert.status.isAlert, true)
        XCTAssertEqual(alert.status.activeIssues, [.chinRest])

        // Remove hand (no wrist visible) -> recovers smoothly to .good after hold
        let noHand1 = makeObs(offset: 2.5)
        let noHand2 = makeObs(offset: 3.4)
        _ = evaluator.evaluate(observation: noHand1, baseline: defaultBaseline, settings: settings, isPaused: false)
        let recovered = evaluator.evaluate(observation: noHand2, baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertEqual(recovered.status, .good)

        // Toggle off ignores chin rest
        evaluator.reset()
        var disabledSettings = settings
        disabledSettings.detectChinRest = false
        let ignored = evaluator.evaluate(observation: obsWithHand, baseline: defaultBaseline, settings: disabledSettings, isPaused: false)
        XCTAssertEqual(ignored.status, .good)
        XCTAssertEqual(ignored.breakdown.chinRestScore, 0.0)
    }

    func testMotionFilterIgnoresBlowingNoseThenTriggersWhenStill() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(
            sensitivity: .medium,
            graceSeconds: 2.0,
            detectChinRest: true,
            ignoreWhileMoving: true
        )

        // Simulate 6 seconds of blowing nose: wrist moves back and forth near face every 0.5s
        let faceBox = NormalizedRect(x: 0.4, y: 0.5, width: 0.2, height: 0.2)
        for step in 0...12 {
            let t = Double(step) * 0.5
            let wristX = (step % 2 == 0) ? 0.48 : 0.55
            let wristY = (step % 2 == 0) ? 0.52 : 0.58
            let obs = PostureObservation(
                timestamp: baseTime.addingTimeInterval(t),
                faceBox: faceBox,
                faceScale: 0.20,
                faceCenterY: 0.60,
                leftWrist: NormalizedPoint(x: wristX, y: wristY)
            )
            let result = evaluator.evaluate(observation: obs, baseline: defaultBaseline, settings: settings, isPaused: false)
            XCTAssertFalse(result.status.isAlert, "Should not alert while hand is moving at t=\(t)")
        }

        // Now hold wrist still at chin past cooldown (1.0s) + graceSeconds (2.0s)
        let stillWrist = NormalizedPoint(x: 0.50, y: 0.52)
        let stillTimes: [TimeInterval] = [6.5, 7.2, 8.2, 9.6]
        var lastResult: EvaluationResult?
        for t in stillTimes {
            let obs = PostureObservation(
                timestamp: baseTime.addingTimeInterval(t),
                faceBox: faceBox,
                faceScale: 0.20,
                faceCenterY: 0.60,
                leftWrist: stillWrist
            )
            lastResult = evaluator.evaluate(observation: obs, baseline: defaultBaseline, settings: settings, isPaused: false)
        }
        XCTAssertEqual(lastResult?.status.isAlert, true)
        XCTAssertEqual(lastResult?.status.activeIssues, [.chinRest])
    }

    func testMotionFilterCanBeDisabled() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(
            sensitivity: .medium,
            graceSeconds: 2.0,
            detectChinRest: true,
            ignoreWhileMoving: false
        )

        let faceBox = NormalizedRect(x: 0.4, y: 0.5, width: 0.2, height: 0.2)
        var lastResult: EvaluationResult?
        for step in 0...5 {
            let t = Double(step) * 0.5
            let wristX = (step % 2 == 0) ? 0.48 : 0.55
            let obs = PostureObservation(
                timestamp: baseTime.addingTimeInterval(t),
                faceBox: faceBox,
                faceScale: 0.20,
                faceCenterY: 0.60,
                leftWrist: NormalizedPoint(x: wristX, y: 0.52)
            )
            lastResult = evaluator.evaluate(observation: obs, baseline: defaultBaseline, settings: settings, isPaused: false)
        }
        XCTAssertEqual(lastResult?.status.isAlert, true)
    }

    func testFaceOcclusionDoesNotAdvanceToAlert() {
        var evaluator = PostureEvaluator(emaAlpha: 1.0)
        let settings = PostureSettings(
            sensitivity: .medium,
            graceSeconds: 2.0,
            ignoreWhileMoving: true
        )

        // Start warning via forward lean
        let warn = evaluator.evaluate(
            observation: makeObs(offset: 0, faceScale: 0.25),
            baseline: defaultBaseline,
            settings: settings,
            isPaused: false
        )
        XCTAssertEqual(warn.status.activeIssues, [.leaningForward])

        // Tissue hides face while shoulders stay visible (hasPresence == true, faceBox == nil)
        let occluded1 = makeObs(offset: 0.5, faceScale: nil, faceCenterY: nil, shoulderWidth: 0.35)
        let occluded2 = makeObs(offset: 2.2, faceScale: nil, faceCenterY: nil, shoulderWidth: 0.35)

        let held = evaluator.evaluate(observation: occluded1, baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertFalse(held.status.isAlert)
        XCTAssertFalse(held.didTriggerNewAlert)

        let resetAfterOcclusion = evaluator.evaluate(observation: occluded2, baseline: defaultBaseline, settings: settings, isPaused: false)
        XCTAssertEqual(resetAfterOcclusion.status, .good)
        XCTAssertFalse(resetAfterOcclusion.didTriggerNewAlert)
    }
}
