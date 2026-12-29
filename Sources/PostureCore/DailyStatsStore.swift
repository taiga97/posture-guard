import Foundation

public struct DailyPostureStats: Codable, Equatable, Sendable {
    public var dateKey: String
    public var goodSeconds: Double
    public var badSeconds: Double
    public var alertCount: Int
    public var currentGoodStreakSeconds: Double
    public var longestGoodStreakSeconds: Double

    public var totalMonitoredSeconds: Double {
        goodSeconds + badSeconds
    }

    public var goodRate: Double? {
        guard totalMonitoredSeconds > 0 else { return nil }
        return goodSeconds / totalMonitoredSeconds
    }

    public init(
        dateKey: String,
        goodSeconds: Double = 0,
        badSeconds: Double = 0,
        alertCount: Int = 0,
        currentGoodStreakSeconds: Double = 0,
        longestGoodStreakSeconds: Double = 0
    ) {
        self.dateKey = dateKey
        self.goodSeconds = goodSeconds
        self.badSeconds = badSeconds
        self.alertCount = alertCount
        self.currentGoodStreakSeconds = currentGoodStreakSeconds
        self.longestGoodStreakSeconds = longestGoodStreakSeconds
    }
}

public protocol StatsPersistence: Sendable {
    func load() -> DailyPostureStats?
    func save(_ stats: DailyPostureStats)
}

public struct UserDefaultsStatsPersistence: StatsPersistence {
    public let suiteName: String?
    public let key: String

    public init(suiteName: String? = nil, key: String = "postureGuard.dailyStats") {
        self.suiteName = suiteName
        self.key = key
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func load() -> DailyPostureStats? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(DailyPostureStats.self, from: data)
    }

    public func save(_ stats: DailyPostureStats) {
        guard let data = try? JSONEncoder().encode(stats) else { return }
        defaults.set(data, forKey: key)
    }
}

/// 当日の監視時間・良い姿勢率・アラート回数・連続キープ時間を管理する
public struct DailyStatsStore {
    public static let maxTickDeltaSeconds: Double = 2.0

    public private(set) var stats: DailyPostureStats
    private let persistence: StatsPersistence?
    private let calendar: Calendar

    public init(
        persistence: StatsPersistence? = nil,
        calendar: Calendar = .current,
        now: Date = Date()
    ) {
        self.persistence = persistence
        self.calendar = calendar
        let todayKey = Self.dateKey(for: now, calendar: calendar)
        if let loaded = persistence?.load(), loaded.dateKey == todayKey {
            self.stats = loaded
        } else {
            self.stats = DailyPostureStats(dateKey: todayKey)
        }
    }

    public static func dateKey(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    @discardableResult
    public mutating func rolloverIfNeeded(now: Date) -> Bool {
        let todayKey = Self.dateKey(for: now, calendar: calendar)
        guard stats.dateKey != todayKey else { return false }
        stats = DailyPostureStats(dateKey: todayKey)
        persistence?.save(stats)
        return true
    }

    /// 1ティック分の結果を記録する。
    /// - `.uncalibrated` / `.paused` / `.away` / `.lookingSideways` は集計対象外（連続記録も維持）。
    /// - `.warning` は悪い姿勢秒数に含めるが、連続記録は `.alert` 発生時のみリセットする。
    public mutating func recordTick(
        status: PostureStatus,
        didTriggerNewAlert: Bool,
        deltaSeconds: Double,
        now: Date
    ) {
        rolloverIfNeeded(now: now)
        let clampedDelta = min(max(deltaSeconds, 0.0), Self.maxTickDeltaSeconds)

        switch status {
        case .uncalibrated, .paused, .away, .lookingSideways:
            return
        case .good:
            stats.goodSeconds += clampedDelta
            stats.currentGoodStreakSeconds += clampedDelta
            stats.longestGoodStreakSeconds = max(
                stats.longestGoodStreakSeconds,
                stats.currentGoodStreakSeconds
            )
        case .warning:
            stats.badSeconds += clampedDelta
        case .alert:
            stats.badSeconds += clampedDelta
            stats.currentGoodStreakSeconds = 0
            if didTriggerNewAlert {
                stats.alertCount += 1
            }
        }

        persistence?.save(stats)
    }

    public mutating func resetToday(now: Date = Date()) {
        stats = DailyPostureStats(dateKey: Self.dateKey(for: now, calendar: calendar))
        persistence?.save(stats)
    }
}
