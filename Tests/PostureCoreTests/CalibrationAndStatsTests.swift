import Foundation
import PostureCore
import XCTest

private final class InMemoryStatsPersistence: StatsPersistence, @unchecked Sendable {
    var stored: DailyPostureStats?

    func load() -> DailyPostureStats? {
        stored
    }

    func save(_ stats: DailyPostureStats) {
        stored = stats
    }
}

final class CalibrationAndStatsTests: XCTestCase {
    private let baseTime = Date(timeIntervalSince1970: 1_700_000_000)

    func testCalibrationRejectsInsufficientSamples() {
        var recorder = CalibrationRecorder(minSamples: 4)
        for i in 0..<3 {
            recorder.add(
                PostureObservation(
                    timestamp: baseTime.addingTimeInterval(Double(i)),
                    faceBox: NormalizedRect(x: 0.4, y: 0.5, width: 0.2, height: 0.2),
                    faceScale: 0.2,
                    faceCenterY: 0.6
                )
            )
        }
        XCTAssertFalse(recorder.isReady)
        XCTAssertThrowsError(try recorder.finalize(at: baseTime)) { error in
            XCTAssertEqual(error as? CalibrationError, .insufficientSamples(collected: 3, required: 4))
        }
    }

    func testCalibrationUsesMedianResistingOutlier() throws {
        var recorder = CalibrationRecorder(minSamples: 4)
        let scales = [0.20, 0.21, 0.20, 0.19, 0.55] // Last sample is outlier
        let pitches = [1.0, 2.0, 1.5, 1.0, 25.0]
        let yaws = [2.0, 3.0, 2.5, 2.0, 40.0]
        let ratios = [0.80, 0.82, 0.79, 0.81, 0.40]
        let tilts = [1.0, 0.0, -1.0, 0.5, 30.0]

        for i in 0..<scales.count {
            recorder.add(
                PostureObservation(
                    timestamp: baseTime.addingTimeInterval(Double(i)),
                    faceBox: NormalizedRect(x: 0.4, y: 0.5, width: scales[i], height: scales[i]),
                    faceScale: scales[i],
                    faceCenterY: 0.60,
                    faceRollDeg: 0.0,
                    facePitchDeg: pitches[i],
                    faceYawDeg: yaws[i],
                    shoulderTiltDeg: tilts[i],
                    headToShoulderRatio: ratios[i]
                )
            )
        }

        let baseline = try recorder.finalize(at: baseTime)
        XCTAssertEqual(baseline.sampleCount, 5)
        XCTAssertEqual(baseline.faceScale, 0.20, accuracy: 0.001)
        XCTAssertEqual(baseline.facePitchDeg, 1.5, accuracy: 0.001)
        XCTAssertEqual(baseline.faceYawDeg ?? 0, 2.5, accuracy: 0.001)
        XCTAssertEqual(baseline.headToShoulderRatio ?? 0, 0.80, accuracy: 0.001)
        XCTAssertEqual(baseline.shoulderTiltDeg ?? 0, 0.5, accuracy: 0.001)
    }

    func testCalibrationHandlesMissingShoulders() throws {
        var recorder = CalibrationRecorder(minSamples: 4)
        for i in 0..<4 {
            recorder.add(
                PostureObservation(
                    timestamp: baseTime.addingTimeInterval(Double(i)),
                    faceBox: NormalizedRect(x: 0.4, y: 0.5, width: 0.2, height: 0.2),
                    faceScale: 0.20,
                    faceCenterY: 0.62
                )
            )
        }
        let baseline = try recorder.finalize(at: baseTime)
        XCTAssertNil(baseline.headToShoulderRatio)
        XCTAssertNil(baseline.shoulderTiltDeg)
    }

    func testDailyStatsExcludesNonMonitoredStatesAndComputesRate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        let persistence = InMemoryStatsPersistence()
        var store = DailyStatsStore(persistence: persistence, calendar: calendar, now: baseTime)

        store.recordTick(status: .uncalibrated, didTriggerNewAlert: false, deltaSeconds: 1.0, now: baseTime)
        store.recordTick(status: .paused, didTriggerNewAlert: false, deltaSeconds: 1.0, now: baseTime)
        store.recordTick(status: .away, didTriggerNewAlert: false, deltaSeconds: 1.0, now: baseTime)
        store.recordTick(status: .lookingSideways, didTriggerNewAlert: false, deltaSeconds: 1.0, now: baseTime)
        XCTAssertNil(store.stats.goodRate)
        XCTAssertEqual(store.stats.totalMonitoredSeconds, 0)

        store.recordTick(status: .good, didTriggerNewAlert: false, deltaSeconds: 1.5, now: baseTime)
        store.recordTick(status: .good, didTriggerNewAlert: false, deltaSeconds: 1.5, now: baseTime)
        store.recordTick(status: .alert(issues: [.leaningForward], elapsed: 4.0), didTriggerNewAlert: true, deltaSeconds: 1.0, now: baseTime)
        store.recordTick(status: .alert(issues: [.leaningForward], elapsed: 5.0), didTriggerNewAlert: false, deltaSeconds: 1.0, now: baseTime)

        XCTAssertEqual(store.stats.goodSeconds, 3.0, accuracy: 0.001)
        XCTAssertEqual(store.stats.badSeconds, 2.0, accuracy: 0.001)
        XCTAssertEqual(store.stats.goodRate ?? 0, 0.6, accuracy: 0.001)
        XCTAssertEqual(store.stats.alertCount, 1)
        XCTAssertEqual(store.stats.currentGoodStreakSeconds, 0, accuracy: 0.001)
        XCTAssertEqual(store.stats.longestGoodStreakSeconds, 3.0, accuracy: 0.001)

        // Ensure reloaded store restores persisted stats for same day
        let reloaded = DailyStatsStore(persistence: persistence, calendar: calendar, now: baseTime)
        XCTAssertEqual(reloaded.stats, store.stats)
    }

    func testDailyStatsClampsOversizedDeltaAndRollsOverAtMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let persistence = InMemoryStatsPersistence()
        var store = DailyStatsStore(persistence: persistence, calendar: calendar, now: baseTime)

        // Huge delta (e.g., sleep wake gap) clamped to 2.0s
        store.recordTick(status: .good, didTriggerNewAlert: false, deltaSeconds: 3600.0, now: baseTime)
        XCTAssertEqual(store.stats.goodSeconds, DailyStatsStore.maxTickDeltaSeconds, accuracy: 0.001)

        // Next day triggers automatic rollover
        let nextDay = baseTime.addingTimeInterval(24 * 3600)
        store.recordTick(status: .good, didTriggerNewAlert: false, deltaSeconds: 1.0, now: nextDay)
        XCTAssertEqual(store.stats.goodSeconds, 1.0, accuracy: 0.001)
        XCTAssertEqual(store.stats.alertCount, 0)
        XCTAssertEqual(store.stats.dateKey, DailyStatsStore.dateKey(for: nextDay, calendar: calendar))
    }
}
