import Foundation

/// 座りっぱなし通知・目の休憩リマインダー（20-20-20）を管理する純粋なトラッカー
public struct WellnessReminderTracker: Sendable {
    public static let maxTickDeltaSeconds: Double = 2.0
    public let eyeResetAwaySeconds: TimeInterval
    public let sedentaryResetAwaySeconds: TimeInterval
    public let sedentaryDisplayDuration: TimeInterval
    public let sedentarySnoozeSeconds: TimeInterval
    public let eyeBreakDisplayDuration: TimeInterval
    public let sedentaryEarlyDismissAwaySeconds: TimeInterval

    private var seatedSeconds: TimeInterval = 0
    private var eyeWorkSeconds: TimeInterval = 0
    private var awayElapsedSeconds: TimeInterval = 0
    private var sedentarySnoozeRemaining: TimeInterval = 0
    private var activeReminder: WellnessReminder?

    public init(
        eyeResetAwaySeconds: TimeInterval = 20.0,
        sedentaryResetAwaySeconds: TimeInterval = 60.0,
        sedentaryDisplayDuration: TimeInterval = 15.0,
        sedentarySnoozeSeconds: TimeInterval = 600.0,
        eyeBreakDisplayDuration: TimeInterval = 20.0,
        sedentaryEarlyDismissAwaySeconds: TimeInterval = 5.0
    ) {
        self.eyeResetAwaySeconds = eyeResetAwaySeconds
        self.sedentaryResetAwaySeconds = sedentaryResetAwaySeconds
        self.sedentaryDisplayDuration = sedentaryDisplayDuration
        self.sedentarySnoozeSeconds = sedentarySnoozeSeconds
        self.eyeBreakDisplayDuration = eyeBreakDisplayDuration
        self.sedentaryEarlyDismissAwaySeconds = sedentaryEarlyDismissAwaySeconds
    }

    public mutating func update(
        isPresent: Bool,
        deltaSeconds: Double,
        settings: PostureSettings,
        now: Date
    ) -> WellnessProgress {
        let clampedDelta = min(max(deltaSeconds, 0.0), Self.maxTickDeltaSeconds)
        var didTriggerNewReminder = false

        if !isPresent {
            awayElapsedSeconds += clampedDelta

            if activeReminder?.kind == .sedentary,
               awayElapsedSeconds >= sedentaryEarlyDismissAwaySeconds {
                activeReminder = nil
            }
            if awayElapsedSeconds >= eyeResetAwaySeconds {
                eyeWorkSeconds = 0
                if activeReminder?.kind == .eyeBreak {
                    activeReminder = nil
                }
            }
            if awayElapsedSeconds >= sedentaryResetAwaySeconds {
                seatedSeconds = 0
                sedentarySnoozeRemaining = 0
                if activeReminder?.kind == .sedentary {
                    activeReminder = nil
                }
            }
        } else {
            awayElapsedSeconds = 0

            if let reminder = activeReminder {
                if now.timeIntervalSince(reminder.startedAt) >= reminder.durationSeconds {
                    switch reminder.kind {
                    case .eyeBreak:
                        eyeWorkSeconds = 0
                    case .sedentary:
                        sedentarySnoozeRemaining = sedentarySnoozeSeconds
                    }
                    activeReminder = nil
                }
            }

            if settings.detectSedentary {
                seatedSeconds += clampedDelta
                sedentarySnoozeRemaining = max(0, sedentarySnoozeRemaining - clampedDelta)
            } else {
                seatedSeconds = 0
                sedentarySnoozeRemaining = 0
                if activeReminder?.kind == .sedentary {
                    activeReminder = nil
                }
            }

            if settings.detectEyeBreak {
                eyeWorkSeconds += clampedDelta
            } else {
                eyeWorkSeconds = 0
                if activeReminder?.kind == .eyeBreak {
                    activeReminder = nil
                }
            }

            if activeReminder == nil {
                let sedentaryTarget = Double(settings.clampedSedentaryMinutes) * 60.0
                let eyeTarget = Double(settings.clampedEyeBreakMinutes) * 60.0

                if settings.detectSedentary
                    && seatedSeconds >= sedentaryTarget
                    && sedentarySnoozeRemaining <= 0 {
                    activeReminder = WellnessReminder(
                        kind: .sedentary,
                        startedAt: now,
                        durationSeconds: sedentaryDisplayDuration,
                        elapsedWorkMinutes: max(1, Int((seatedSeconds / 60.0).rounded()))
                    )
                    didTriggerNewReminder = true
                } else if settings.detectEyeBreak
                    && eyeWorkSeconds >= eyeTarget {
                    activeReminder = WellnessReminder(
                        kind: .eyeBreak,
                        startedAt: now,
                        durationSeconds: eyeBreakDisplayDuration,
                        elapsedWorkMinutes: max(1, Int((eyeWorkSeconds / 60.0).rounded()))
                    )
                    didTriggerNewReminder = true
                }
            }
        }

        let remaining: TimeInterval
        if let reminder = activeReminder {
            remaining = max(0, reminder.durationSeconds - now.timeIntervalSince(reminder.startedAt))
        } else {
            remaining = 0
        }

        return WellnessProgress(
            seatedSeconds: seatedSeconds,
            eyeWorkSeconds: eyeWorkSeconds,
            activeReminder: activeReminder,
            remainingReminderSeconds: remaining,
            didTriggerNewReminder: didTriggerNewReminder
        )
    }

    public mutating func recordIdleGap(seconds: TimeInterval) {
        activeReminder = nil
        awayElapsedSeconds = 0
        if seconds >= eyeResetAwaySeconds {
            eyeWorkSeconds = 0
        }
        if seconds >= sedentaryResetAwaySeconds {
            seatedSeconds = 0
            sedentarySnoozeRemaining = 0
        }
    }

    public mutating func resetAll() {
        seatedSeconds = 0
        eyeWorkSeconds = 0
        awayElapsedSeconds = 0
        sedentarySnoozeRemaining = 0
        activeReminder = nil
    }

    public mutating func resetSedentary() {
        seatedSeconds = 0
        sedentarySnoozeRemaining = 0
        if activeReminder?.kind == .sedentary {
            activeReminder = nil
        }
    }

    public mutating func resetEyeBreak() {
        eyeWorkSeconds = 0
        if activeReminder?.kind == .eyeBreak {
            activeReminder = nil
        }
    }
}
