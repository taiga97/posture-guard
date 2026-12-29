import Foundation

/// EMA平滑化・横向きガード・猶予秒数・ヒステリシス・離席判定を備えた純粋な姿勢評価器
public struct PostureEvaluator: Sendable {
    public let emaAlpha: Double
    public let awayThresholdSeconds: TimeInterval
    public let recoveryScoreThreshold: Double
    public let recoveryHoldSeconds: TimeInterval

    private struct SmoothedMetrics: Sendable {
        var faceScale: Double?
        var faceCenterY: Double?
        var facePitchDeg: Double?
        var faceRollDeg: Double?
        var faceYawDeg: Double?
        var headToShoulderRatio: Double?
        var shoulderTiltDeg: Double?
        var handNearFaceProximity: Double?

        mutating func update(with obs: PostureObservation, alpha: Double) {
            faceScale = Self.blend(current: faceScale, incoming: obs.faceScale, alpha: alpha)
            faceCenterY = Self.blend(current: faceCenterY, incoming: obs.faceCenterY, alpha: alpha)
            facePitchDeg = Self.blend(current: facePitchDeg, incoming: obs.facePitchDeg, alpha: alpha)
            faceRollDeg = Self.blend(current: faceRollDeg, incoming: obs.faceRollDeg, alpha: alpha)
            faceYawDeg = Self.blend(current: faceYawDeg, incoming: obs.faceYawDeg, alpha: alpha)
            headToShoulderRatio = Self.blend(current: headToShoulderRatio, incoming: obs.headToShoulderRatio, alpha: alpha)
            shoulderTiltDeg = Self.blend(current: shoulderTiltDeg, incoming: obs.shoulderTiltDeg, alpha: alpha)

            let rawHandProximity = Self.computeHandNearFaceProximity(obs: obs)
            handNearFaceProximity = Self.blend(current: handNearFaceProximity, incoming: rawHandProximity, alpha: alpha)
        }

        private static func computeHandNearFaceProximity(obs: PostureObservation) -> Double {
            guard let face = obs.faceBox else { return 0.0 }
            let anchorX = face.midX
            let anchorY = face.y + face.height * 0.15
            let w = max(face.width, 0.05)
            let h = max(face.height, 0.05)

            var minDist = Double.greatestFiniteMagnitude
            for wrist in [obs.leftWrist, obs.rightWrist].compactMap({ $0 }) {
                let dx = (wrist.x - anchorX) / w
                let dy = (wrist.y - anchorY) / h
                let dist = hypot(dx, dy)
                if dist < minDist {
                    minDist = dist
                }
            }
            guard minDist < Double.greatestFiniteMagnitude else { return 0.0 }
            return max(0.0, 1.0 - minDist / 1.8)
        }

        private static func blend(current: Double?, incoming: Double?, alpha: Double) -> Double? {
            guard let incoming else { return current }
            guard let current else { return incoming }
            return current + alpha * (incoming - current)
        }
    }

    private var smoothed = SmoothedMetrics()
    private var missingSince: Date?
    private var isAway: Bool = false
    private var badSince: Date?
    private var recoverySince: Date?
    private var isInAlert: Bool = false
    private var activeIssues: [PostureIssueKind] = []
    private var lastStatus: PostureStatus = .good
    private var lastBreakdown: PostureMetricsBreakdown = .zero

    public init(
        emaAlpha: Double = 0.28,
        awayThresholdSeconds: TimeInterval = 3.0,
        recoveryScoreThreshold: Double = 0.80,
        recoveryHoldSeconds: TimeInterval = 0.8
    ) {
        self.emaAlpha = min(max(emaAlpha, 0.05), 1.0)
        self.awayThresholdSeconds = awayThresholdSeconds
        self.recoveryScoreThreshold = recoveryScoreThreshold
        self.recoveryHoldSeconds = recoveryHoldSeconds
    }

    public mutating func reset() {
        smoothed = SmoothedMetrics()
        missingSince = nil
        isAway = false
        badSince = nil
        recoverySince = nil
        isInAlert = false
        activeIssues = []
        lastStatus = .good
        lastBreakdown = .zero
    }

    public mutating func evaluate(
        observation: PostureObservation,
        baseline: PostureBaseline?,
        settings: PostureSettings,
        isPaused: Bool
    ) -> EvaluationResult {
        if isPaused {
            reset()
            return EvaluationResult(status: .paused, breakdown: .zero, didTriggerNewAlert: false)
        }

        guard let baseline else {
            reset()
            return EvaluationResult(status: .uncalibrated, breakdown: .zero, didTriggerNewAlert: false)
        }

        if !observation.hasPresence {
            if missingSince == nil {
                missingSince = observation.timestamp
            }
            if let since = missingSince,
               observation.timestamp.timeIntervalSince(since) >= awayThresholdSeconds {
                smoothed = SmoothedMetrics()
                badSince = nil
                recoverySince = nil
                isInAlert = false
                activeIssues = []
                isAway = true
                lastStatus = .away
                lastBreakdown = .zero
                return EvaluationResult(status: .away, breakdown: .zero, didTriggerNewAlert: false)
            }
            return EvaluationResult(status: lastStatus, breakdown: lastBreakdown, didTriggerNewAlert: false)
        }

        missingSince = nil
        if isAway {
            isAway = false
            smoothed = SmoothedMetrics()
            badSince = nil
            recoverySince = nil
            isInAlert = false
            activeIssues = []
        }

        smoothed.update(with: observation, alpha: emaAlpha)

        guard let faceScale = smoothed.faceScale, let faceCenterY = smoothed.faceCenterY else {
            lastStatus = .good
            lastBreakdown = .zero
            return EvaluationResult(status: .good, breakdown: .zero, didTriggerNewAlert: false)
        }

        let m = settings.sensitivity.multiplier
        let isTurnedSideways = abs(smoothed.faceYawDeg ?? 0.0) > 35.0

        // 1. 前屈み（画面接近・うつむき）
        let forwardLeanScore: Double
        if settings.detectForwardLean {
            let scaleThreshold = 1.0 + 0.18 * m + (isTurnedSideways ? 0.10 : 0.0)
            let scaleRatio = faceScale / max(baseline.faceScale, 0.01)
            let scaleScore = max(0.0, (scaleRatio - 1.0) / max(scaleThreshold - 1.0, 0.01))

            let pitchThreshold = 14.0 * m
            let pitchDelta = (smoothed.facePitchDeg ?? baseline.facePitchDeg) - baseline.facePitchDeg
            let pitchScore = max(0.0, pitchDelta / max(pitchThreshold, 1.0))

            forwardLeanScore = max(scaleScore, pitchScore)
        } else {
            forwardLeanScore = 0.0
        }

        // 2. 猫背（頭の沈み込み・頭肩比の減少）
        let slouchScore: Double
        if settings.detectSlouching {
            let dropThreshold = 0.35 * m
            let normalizedDrop = (baseline.faceCenterY - faceCenterY) / max(baseline.faceScale, 0.05)
            let dropScore = max(0.0, normalizedDrop / max(dropThreshold, 0.01))

            let ratioScore: Double
            if let baseRatio = baseline.headToShoulderRatio,
               let currentRatio = smoothed.headToShoulderRatio {
                let ratioDropThreshold = 0.14 * m
                let ratioDrop = baseRatio - currentRatio
                ratioScore = max(0.0, ratioDrop / max(ratioDropThreshold, 0.01))
            } else {
                ratioScore = 0.0
            }

            slouchScore = max(dropScore, ratioScore)
        } else {
            slouchScore = 0.0
        }

        // 3. 首・肩の傾き
        let tiltScore: Double
        if settings.detectTilt {
            let rollThreshold = 12.0 * m
            let rollDelta = abs((smoothed.faceRollDeg ?? baseline.faceRollDeg) - baseline.faceRollDeg)
            let rollScore = rollDelta / max(rollThreshold, 1.0)

            let shoulderScore: Double
            if let baseTilt = baseline.shoulderTiltDeg,
               let currentTilt = smoothed.shoulderTiltDeg {
                let shoulderThreshold = 10.0 * m
                shoulderScore = abs(currentTilt - baseTilt) / max(shoulderThreshold, 1.0)
            } else {
                shoulderScore = 0.0
            }

            tiltScore = max(rollScore, shoulderScore)
        } else {
            tiltScore = 0.0
        }

        // 4. 頬杖・顔への手つき
        let chinRestScore: Double
        if settings.detectChinRest {
            let chinThreshold = 0.48 * m
            chinRestScore = max(0.0, (smoothed.handNearFaceProximity ?? 0.0) / max(chinThreshold, 0.05))
        } else {
            chinRestScore = 0.0
        }

        let breakdown = PostureMetricsBreakdown(
            forwardLeanScore: forwardLeanScore,
            slouchScore: slouchScore,
            tiltScore: tiltScore,
            chinRestScore: chinRestScore
        )
        lastBreakdown = breakdown

        let crossingIssues = PostureIssueKind.allCases
            .filter { breakdown.score(for: $0) >= 1.0 }
            .sorted { breakdown.score(for: $0) > breakdown.score(for: $1) }
        let maxScore = max(forwardLeanScore, slouchScore, tiltScore, chinRestScore)

        let grace = settings.clampedGraceSeconds

        if badSince == nil {
            if !crossingIssues.isEmpty {
                badSince = observation.timestamp
                recoverySince = nil
                activeIssues = crossingIssues
                if grace <= 0 {
                    isInAlert = true
                    let status = PostureStatus.alert(issues: activeIssues, elapsed: 0)
                    lastStatus = status
                    return EvaluationResult(status: status, breakdown: breakdown, didTriggerNewAlert: true)
                }
                let status = PostureStatus.warning(issues: activeIssues, elapsed: 0)
                lastStatus = status
                return EvaluationResult(status: status, breakdown: breakdown, didTriggerNewAlert: false)
            }
            lastStatus = .good
            return EvaluationResult(status: .good, breakdown: breakdown, didTriggerNewAlert: false)
        }

        // 既に悪い状態（warning / alert）にあるとき
        if !crossingIssues.isEmpty {
            recoverySince = nil
            activeIssues = crossingIssues
        } else if maxScore < recoveryScoreThreshold {
            if recoverySince == nil {
                recoverySince = observation.timestamp
            }
            if let rSince = recoverySince,
               observation.timestamp.timeIntervalSince(rSince) >= recoveryHoldSeconds {
                badSince = nil
                recoverySince = nil
                activeIssues = []
                isInAlert = false
                lastStatus = .good
                return EvaluationResult(status: .good, breakdown: breakdown, didTriggerNewAlert: false)
            }
        } else {
            // ヒステリシス帯（0.80 <= maxScore < 1.0）では解除タイマーを戻す
            recoverySince = nil
        }

        let elapsed = max(0.0, observation.timestamp.timeIntervalSince(badSince!))
        if elapsed >= grace {
            let newlyTriggered = !isInAlert
            isInAlert = true
            let status = PostureStatus.alert(issues: activeIssues, elapsed: elapsed)
            lastStatus = status
            return EvaluationResult(status: status, breakdown: breakdown, didTriggerNewAlert: newlyTriggered)
        } else {
            let status = PostureStatus.warning(issues: activeIssues, elapsed: elapsed)
            lastStatus = status
            return EvaluationResult(status: status, breakdown: breakdown, didTriggerNewAlert: false)
        }
    }
}
