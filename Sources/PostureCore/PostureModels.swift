import Foundation

public struct NormalizedPoint: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct NormalizedRect: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var midX: Double { x + width * 0.5 }
    public var midY: Double { y + height * 0.5 }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
}

public struct OverlayGeometry: Codable, Equatable, Sendable {
    public let faceBox: NormalizedRect?
    public let nose: NormalizedPoint?
    public let neck: NormalizedPoint?
    public let leftShoulder: NormalizedPoint?
    public let rightShoulder: NormalizedPoint?
    public let leftWrist: NormalizedPoint?
    public let rightWrist: NormalizedPoint?

    public init(
        faceBox: NormalizedRect? = nil,
        nose: NormalizedPoint? = nil,
        neck: NormalizedPoint? = nil,
        leftShoulder: NormalizedPoint? = nil,
        rightShoulder: NormalizedPoint? = nil,
        leftWrist: NormalizedPoint? = nil,
        rightWrist: NormalizedPoint? = nil
    ) {
        self.faceBox = faceBox
        self.nose = nose
        self.neck = neck
        self.leftShoulder = leftShoulder
        self.rightShoulder = rightShoulder
        self.leftWrist = leftWrist
        self.rightWrist = rightWrist
    }

    public static let empty = OverlayGeometry()
}

/// 1フレーム分の姿勢解析スナップショット（Visionの左下原点・正規化座標）
public struct PostureObservation: Equatable, Sendable {
    public let timestamp: Date
    public let faceBox: NormalizedRect?
    public let faceScale: Double?
    public let faceCenterY: Double?
    public let faceRollDeg: Double?
    /// 正の値が「下を向いている（うつむき）」
    public let facePitchDeg: Double?
    public let faceYawDeg: Double?
    public let shoulderMidY: Double?
    public let shoulderWidth: Double?
    /// [-90, 90] 度に正規化した肩ラインの傾き
    public let shoulderTiltDeg: Double?
    /// (nose.y - shoulderMidY) / shoulderWidth
    public let headToShoulderRatio: Double?
    public let leftWrist: NormalizedPoint?
    public let rightWrist: NormalizedPoint?
    public let overlayPoints: OverlayGeometry

    public var hasPresence: Bool {
        faceBox != nil || shoulderWidth != nil
    }

    public init(
        timestamp: Date,
        faceBox: NormalizedRect? = nil,
        faceScale: Double? = nil,
        faceCenterY: Double? = nil,
        faceRollDeg: Double? = nil,
        facePitchDeg: Double? = nil,
        faceYawDeg: Double? = nil,
        shoulderMidY: Double? = nil,
        shoulderWidth: Double? = nil,
        shoulderTiltDeg: Double? = nil,
        headToShoulderRatio: Double? = nil,
        leftWrist: NormalizedPoint? = nil,
        rightWrist: NormalizedPoint? = nil,
        overlayPoints: OverlayGeometry = .empty
    ) {
        self.timestamp = timestamp
        self.faceBox = faceBox
        self.faceScale = faceScale
        self.faceCenterY = faceCenterY
        self.faceRollDeg = faceRollDeg
        self.facePitchDeg = facePitchDeg
        self.faceYawDeg = faceYawDeg
        self.shoulderMidY = shoulderMidY
        self.shoulderWidth = shoulderWidth
        self.shoulderTiltDeg = shoulderTiltDeg
        self.headToShoulderRatio = headToShoulderRatio
        self.leftWrist = leftWrist
        self.rightWrist = rightWrist
        self.overlayPoints = overlayPoints
    }
}

public struct PostureBaseline: Codable, Equatable, Sendable {
    public let faceScale: Double
    public let faceCenterY: Double
    public let facePitchDeg: Double
    public let faceRollDeg: Double
    public let faceYawDeg: Double?
    public let headToShoulderRatio: Double?
    public let shoulderTiltDeg: Double?
    public let calibratedAt: Date
    public let sampleCount: Int

    public init(
        faceScale: Double,
        faceCenterY: Double,
        facePitchDeg: Double,
        faceRollDeg: Double,
        faceYawDeg: Double? = nil,
        headToShoulderRatio: Double? = nil,
        shoulderTiltDeg: Double? = nil,
        calibratedAt: Date,
        sampleCount: Int
    ) {
        self.faceScale = faceScale
        self.faceCenterY = faceCenterY
        self.facePitchDeg = facePitchDeg
        self.faceRollDeg = faceRollDeg
        self.faceYawDeg = faceYawDeg
        self.headToShoulderRatio = headToShoulderRatio
        self.shoulderTiltDeg = shoulderTiltDeg
        self.calibratedAt = calibratedAt
        self.sampleCount = sampleCount
    }
}

public enum SensitivityPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case relaxed
    case low
    case medium
    case high

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .relaxed: return "ゆるめ"
        case .low: return "控えめ"
        case .medium: return "標準"
        case .high: return "厳しめ"
        }
    }

    public var multiplier: Double {
        switch self {
        case .relaxed: return 1.80
        case .low: return 1.35
        case .medium: return 1.00
        case .high: return 0.75
        }
    }
}

public enum AlertPosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case topCenter
    case topRight
    case center
    case bottomCenter

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .topCenter: return "上部中央"
        case .topRight: return "右上"
        case .center: return "画面中央"
        case .bottomCenter: return "下部中央"
        }
    }
}

public enum AlertSizePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case compact
    case standard
    case large
    case extraLarge

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compact: return "小さめ"
        case .standard: return "標準"
        case .large: return "大きめ"
        case .extraLarge: return "特大"
        }
    }
}

public enum AlertStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case subtle
    case vivid
    case screenGlow

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .subtle: return "さりげない"
        case .vivid: return "くっきり強調"
        case .screenGlow: return "画面の縁も光らせる"
        }
    }
}

public enum AlertColorPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case pink

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .red: return "レッド"
        case .orange: return "オレンジ"
        case .yellow: return "イエロー"
        case .green: return "グリーン"
        case .blue: return "ブルー"
        case .purple: return "パープル"
        case .pink: return "ピンク"
        }
    }
}

public struct PostureSettings: Codable, Equatable, Sendable {
    public var sensitivity: SensitivityPreset
    public var toleranceMultiplier: Double
    public var graceSeconds: Double
    public var detectForwardLean: Bool
    public var detectSlouching: Bool
    public var detectTilt: Bool
    public var detectChinRest: Bool
    public var detectSedentary: Bool
    public var sedentaryMinutes: Int
    public var detectEyeBreak: Bool
    public var eyeBreakMinutes: Int
    public var ignoreWhileMoving: Bool
    public var ignoreWhileLookingSideways: Bool
    public var selectedCameraID: String?
    public var alertPosition: AlertPosition
    public var alertSize: AlertSizePreset
    public var alertStyle: AlertStyle
    public var alertColor: AlertColorPreset
    public var alertSoundEnabled: Bool
    public var quickPauseMinutes: Int
    public var showInDock: Bool

    public static let minGraceSeconds: Double = 2.0
    public static let maxGraceSeconds: Double = 15.0
    public static let minToleranceMultiplier: Double = 0.60
    public static let maxToleranceMultiplier: Double = 2.50
    public static let quickToleranceStep: Double = 0.15
    public static let sedentaryMinuteOptions: [Int] = [20, 30, 45, 60, 90, 120]
    public static let eyeBreakMinuteOptions: [Int] = [15, 20, 30, 45]
    public static let quickPauseMinuteOptions: [Int] = [3, 5, 10, 15, 20, 30, 45, 60]

    public var clampedToleranceMultiplier: Double {
        min(max(toleranceMultiplier, Self.minToleranceMultiplier), Self.maxToleranceMultiplier)
    }

    public mutating func applySensitivityPreset(_ preset: SensitivityPreset) {
        sensitivity = preset
        toleranceMultiplier = preset.multiplier
    }

    public mutating func adjustTolerance(by delta: Double) {
        let raw = clampedToleranceMultiplier + delta
        let stepped = (raw * 20.0).rounded() / 20.0
        toleranceMultiplier = min(max(stepped, Self.minToleranceMultiplier), Self.maxToleranceMultiplier)
    }

    public var clampedGraceSeconds: Double {
        min(max(graceSeconds, Self.minGraceSeconds), Self.maxGraceSeconds)
    }

    public var clampedSedentaryMinutes: Int {
        min(max(sedentaryMinutes, 15), 120)
    }

    public var clampedEyeBreakMinutes: Int {
        min(max(eyeBreakMinutes, 10), 60)
    }

    public var clampedQuickPauseMinutes: Int {
        min(max(quickPauseMinutes, 1), 180)
    }

    public init(
        sensitivity: SensitivityPreset = .medium,
        toleranceMultiplier: Double? = nil,
        graceSeconds: Double = 4.0,
        detectForwardLean: Bool = true,
        detectSlouching: Bool = true,
        detectTilt: Bool = true,
        detectChinRest: Bool = true,
        detectSedentary: Bool = true,
        sedentaryMinutes: Int = 90,
        detectEyeBreak: Bool = true,
        eyeBreakMinutes: Int = 20,
        ignoreWhileMoving: Bool = true,
        ignoreWhileLookingSideways: Bool = true,
        selectedCameraID: String? = nil,
        alertPosition: AlertPosition = .topCenter,
        alertSize: AlertSizePreset = .standard,
        alertStyle: AlertStyle = .screenGlow,
        alertColor: AlertColorPreset = .red,
        alertSoundEnabled: Bool = false,
        quickPauseMinutes: Int = 10,
        showInDock: Bool = true
    ) {
        self.sensitivity = sensitivity
        self.toleranceMultiplier = toleranceMultiplier ?? sensitivity.multiplier
        self.graceSeconds = graceSeconds
        self.detectForwardLean = detectForwardLean
        self.detectSlouching = detectSlouching
        self.detectTilt = detectTilt
        self.detectChinRest = detectChinRest
        self.detectSedentary = detectSedentary
        self.sedentaryMinutes = sedentaryMinutes
        self.detectEyeBreak = detectEyeBreak
        self.eyeBreakMinutes = eyeBreakMinutes
        self.ignoreWhileMoving = ignoreWhileMoving
        self.ignoreWhileLookingSideways = ignoreWhileLookingSideways
        self.selectedCameraID = selectedCameraID
        self.alertPosition = alertPosition
        self.alertSize = alertSize
        self.alertStyle = alertStyle
        self.alertColor = alertColor
        self.alertSoundEnabled = alertSoundEnabled
        self.quickPauseMinutes = quickPauseMinutes
        self.showInDock = showInDock
    }

    private enum CodingKeys: String, CodingKey {
        case sensitivity
        case toleranceMultiplier
        case graceSeconds
        case detectForwardLean
        case detectSlouching
        case detectTilt
        case detectChinRest
        case detectSedentary
        case sedentaryMinutes
        case detectEyeBreak
        case eyeBreakMinutes
        case ignoreWhileMoving
        case ignoreWhileLookingSideways
        case selectedCameraID
        case alertPosition
        case alertSize
        case alertStyle
        case alertColor
        case alertSoundEnabled
        case quickPauseMinutes
        case showInDock
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedSensitivity = try container.decodeIfPresent(SensitivityPreset.self, forKey: .sensitivity) ?? .medium
        self.sensitivity = decodedSensitivity
        self.toleranceMultiplier = try container.decodeIfPresent(Double.self, forKey: .toleranceMultiplier) ?? decodedSensitivity.multiplier
        self.graceSeconds = try container.decodeIfPresent(Double.self, forKey: .graceSeconds) ?? 4.0
        self.detectForwardLean = try container.decodeIfPresent(Bool.self, forKey: .detectForwardLean) ?? true
        self.detectSlouching = try container.decodeIfPresent(Bool.self, forKey: .detectSlouching) ?? true
        self.detectTilt = try container.decodeIfPresent(Bool.self, forKey: .detectTilt) ?? true
        self.detectChinRest = try container.decodeIfPresent(Bool.self, forKey: .detectChinRest) ?? true
        self.detectSedentary = try container.decodeIfPresent(Bool.self, forKey: .detectSedentary) ?? true
        self.sedentaryMinutes = try container.decodeIfPresent(Int.self, forKey: .sedentaryMinutes) ?? 90
        self.detectEyeBreak = try container.decodeIfPresent(Bool.self, forKey: .detectEyeBreak) ?? true
        self.eyeBreakMinutes = try container.decodeIfPresent(Int.self, forKey: .eyeBreakMinutes) ?? 20
        self.ignoreWhileMoving = try container.decodeIfPresent(Bool.self, forKey: .ignoreWhileMoving) ?? true
        self.ignoreWhileLookingSideways = try container.decodeIfPresent(Bool.self, forKey: .ignoreWhileLookingSideways) ?? true
        self.selectedCameraID = try container.decodeIfPresent(String.self, forKey: .selectedCameraID)
        self.alertPosition = try container.decodeIfPresent(AlertPosition.self, forKey: .alertPosition) ?? .topCenter
        self.alertSize = try container.decodeIfPresent(AlertSizePreset.self, forKey: .alertSize) ?? .standard
        self.alertStyle = try container.decodeIfPresent(AlertStyle.self, forKey: .alertStyle) ?? .screenGlow
        self.alertColor = try container.decodeIfPresent(AlertColorPreset.self, forKey: .alertColor) ?? .red
        self.alertSoundEnabled = try container.decodeIfPresent(Bool.self, forKey: .alertSoundEnabled) ?? false
        self.quickPauseMinutes = try container.decodeIfPresent(Int.self, forKey: .quickPauseMinutes) ?? 10
        self.showInDock = try container.decodeIfPresent(Bool.self, forKey: .showInDock) ?? true
    }
}

public enum PostureIssueKind: String, Codable, Hashable, CaseIterable, Identifiable, Sendable {
    case leaningForward
    case slouching
    case tilted
    case chinRest

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .leaningForward: return "前屈み"
        case .slouching: return "猫背"
        case .tilted: return "首・肩の傾き"
        case .chinRest: return "頬杖・手つき"
        }
    }

    public var alertTitle: String {
        switch self {
        case .leaningForward: return "前屈みになっています"
        case .slouching: return "猫背になっています"
        case .tilted: return "首や肩が傾いています"
        case .chinRest: return "頬杖や顔への手つきが続いています"
        }
    }

    public var hint: String {
        switch self {
        case .leaningForward: return "画面から少し離れて背筋を伸ばしましょう"
        case .slouching: return "頭を起こし、肩を軽く後ろに引きましょう"
        case .tilted: return "顔と肩のラインを水平に戻しましょう"
        case .chinRest: return "手を下ろして、頭を首の上で支えましょう"
        }
    }

    public var symbolName: String {
        switch self {
        case .leaningForward: return "arrow.forward.circle.fill"
        case .slouching: return "arrow.down.circle.fill"
        case .tilted: return "rotate.right.fill"
        case .chinRest: return "hand.raised.fill"
        }
    }
}

public enum WellnessReminderKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case sedentary
    case eyeBreak

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .sedentary: return "座りっぱなし"
        case .eyeBreak: return "目の休憩"
        }
    }

    public var alertTitle: String {
        switch self {
        case .sedentary: return "座りっぱなしになっています"
        case .eyeBreak: return "目の休憩タイム（20-20-20）"
        }
    }

    public var hint: String {
        switch self {
        case .sedentary: return "少し立ち上がって肩や腰を伸ばしましょう"
        case .eyeBreak: return "遠くを見て目を休めましょう"
        }
    }

    public var symbolName: String {
        switch self {
        case .sedentary: return "figure.walk"
        case .eyeBreak: return "eye.fill"
        }
    }
}

public struct WellnessReminder: Equatable, Sendable {
    public let kind: WellnessReminderKind
    public let startedAt: Date
    public let durationSeconds: TimeInterval
    public let elapsedWorkMinutes: Int

    public init(
        kind: WellnessReminderKind,
        startedAt: Date,
        durationSeconds: TimeInterval,
        elapsedWorkMinutes: Int
    ) {
        self.kind = kind
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.elapsedWorkMinutes = elapsedWorkMinutes
    }
}

public struct WellnessProgress: Equatable, Sendable {
    public let seatedSeconds: TimeInterval
    public let eyeWorkSeconds: TimeInterval
    public let activeReminder: WellnessReminder?
    public let remainingReminderSeconds: TimeInterval
    public let didTriggerNewReminder: Bool

    public static let initial = WellnessProgress(
        seatedSeconds: 0,
        eyeWorkSeconds: 0,
        activeReminder: nil,
        remainingReminderSeconds: 0,
        didTriggerNewReminder: false
    )

    public init(
        seatedSeconds: TimeInterval,
        eyeWorkSeconds: TimeInterval,
        activeReminder: WellnessReminder?,
        remainingReminderSeconds: TimeInterval,
        didTriggerNewReminder: Bool
    ) {
        self.seatedSeconds = seatedSeconds
        self.eyeWorkSeconds = eyeWorkSeconds
        self.activeReminder = activeReminder
        self.remainingReminderSeconds = remainingReminderSeconds
        self.didTriggerNewReminder = didTriggerNewReminder
    }
}

/// UI表示用の正規化スコア（1.0以上でしきい値超過）
public struct PostureMetricsBreakdown: Equatable, Sendable {
    public let forwardLeanScore: Double
    public let slouchScore: Double
    public let tiltScore: Double
    public let chinRestScore: Double

    public static let zero = PostureMetricsBreakdown(
        forwardLeanScore: 0,
        slouchScore: 0,
        tiltScore: 0,
        chinRestScore: 0
    )

    public init(
        forwardLeanScore: Double,
        slouchScore: Double,
        tiltScore: Double,
        chinRestScore: Double = 0
    ) {
        self.forwardLeanScore = forwardLeanScore
        self.slouchScore = slouchScore
        self.tiltScore = tiltScore
        self.chinRestScore = chinRestScore
    }

    public func score(for kind: PostureIssueKind) -> Double {
        switch kind {
        case .leaningForward: return forwardLeanScore
        case .slouching: return slouchScore
        case .tilted: return tiltScore
        case .chinRest: return chinRestScore
        }
    }
}

public enum PostureStatus: Equatable, Sendable {
    case uncalibrated
    case paused
    case away
    case lookingSideways
    case good
    case warning(issues: [PostureIssueKind], elapsed: TimeInterval)
    case alert(issues: [PostureIssueKind], elapsed: TimeInterval)

    public var isAlert: Bool {
        if case .alert = self { return true }
        return false
    }

    public var activeIssues: [PostureIssueKind] {
        switch self {
        case .warning(let issues, _), .alert(let issues, _):
            return issues
        default:
            return []
        }
    }
}

public struct EvaluationResult: Equatable, Sendable {
    public let status: PostureStatus
    public let breakdown: PostureMetricsBreakdown
    public let didTriggerNewAlert: Bool

    public init(
        status: PostureStatus,
        breakdown: PostureMetricsBreakdown,
        didTriggerNewAlert: Bool
    ) {
        self.status = status
        self.breakdown = breakdown
        self.didTriggerNewAlert = didTriggerNewAlert
    }
}
