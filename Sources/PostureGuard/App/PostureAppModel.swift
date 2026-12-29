import AppKit
@preconcurrency import AVFoundation
import Foundation
import PostureCore
import SwiftUI

public enum CalibrationPhase: Equatable, Sendable {
    case idle
    case countdown(secondsRemaining: Int)
    case capturing(collected: Int, target: Int)
    case succeeded
    case failed(message: String)
}

@MainActor
public final class MenuBarIconModel: ObservableObject {
    @Published public var symbolName: String = "scope"
    @Published public var accessibilityLabel: String = "猫背レーダー"
}

@MainActor
public final class PostureAppModel: ObservableObject {
    public static let shared = PostureAppModel()

    private static let baselineKey = "postureGuard.baseline"
    private static let settingsKey = "postureGuard.settings"

    public let menuBarIcon = MenuBarIconModel()
    public var onOpenPreviewWindow: (() -> Void)?
    public var onShowInDockChanged: ((Bool) -> Void)?

    @Published public private(set) var status: PostureStatus = .uncalibrated
    @Published public private(set) var breakdown: PostureMetricsBreakdown = .zero
    @Published public private(set) var latestObservation: PostureObservation?
    @Published public private(set) var isPreviewWindowVisible: Bool = false
    @Published public private(set) var baseline: PostureBaseline?
    @Published public var settings: PostureSettings {
        didSet {
            guard settings != oldValue else { return }
            persistSettings()
            if settings.selectedCameraID != oldValue.selectedCameraID {
                captureService.selectCamera(id: settings.selectedCameraID)
            }
            if settings.showInDock != oldValue.showInDock {
                onShowInDockChanged?(settings.showInDock)
            }
            if settings.alertPosition != oldValue.alertPosition
                || settings.alertSize != oldValue.alertSize
                || settings.alertStyle != oldValue.alertStyle
                || settings.alertColor != oldValue.alertColor
                || settings.quickPauseMinutes != oldValue.quickPauseMinutes
                || settings.toleranceMultiplier != oldValue.toleranceMultiplier {
                refreshVisibleAlert()
            }
        }
    }
    @Published public private(set) var stats: DailyPostureStats
    @Published public private(set) var wellnessProgress: WellnessProgress = .initial
    @Published public private(set) var isPaused: Bool = false
    @Published public private(set) var pauseRemainingSeconds: Int?
    @Published public private(set) var isSystemSuspended: Bool = false
    @Published public private(set) var isRunningCapture: Bool = false
    @Published public private(set) var cameraAuthStatus: AVAuthorizationStatus = .notDetermined
    @Published public private(set) var availableCameras: [CameraDeviceInfo] = []
    @Published public private(set) var calibrationPhase: CalibrationPhase = .idle
    @Published public private(set) var lastError: String?
    @Published public private(set) var isTestAlertActive: Bool = false
    @Published public private(set) var launchAtLoginStatus: LaunchAtLoginStatus = .disabled
    @Published public private(set) var launchAtLoginError: String?

    public var isLaunchAtLoginEnabled: Bool {
        launchAtLoginStatus == .enabled
    }

    private let launchAtLoginService = LaunchAtLoginService()
    private var evaluator = PostureEvaluator()
    private var wellnessTracker = WellnessReminderTracker()
    private var calibrationRecorder = CalibrationRecorder(minSamples: 4)
    private let targetCalibrationSamples = 5
    private var isCapturingCalibration = false
    private var showCalibrationInHUD = false
    private var calibrationTask: Task<Void, Never>?
    private var captureTimeoutTask: Task<Void, Never>?
    private var calibrationFailureDismissTask: Task<Void, Never>?
    private var testAlertTask: Task<Void, Never>?
    private var pauseTimer: Timer?
    private var pauseUntilDate: Date?
    private var idleStartDate: Date?
    private var lastTickDate: Date?
    private var hasStartedLifecycle = false
    private var isScreenLocked = false
    private var isSystemSleeping = false

    private var statsStore: DailyStatsStore
    private let alertController = FloatingAlertWindowController()
    private var captureService: CameraCaptureService!
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []

    public var previewSession: AVCaptureSession {
        captureService.session
    }

    public var menuBarSymbolName: String {
        if isPaused || isSystemSuspended {
            return "pause.circle"
        }
        switch status {
        case .uncalibrated:
            return "scope"
        case .paused:
            return "pause.circle"
        case .away:
            return "person.slash"
        case .lookingSideways:
            return "arrow.left.and.right.circle"
        case .good:
            return "figure.stand"
        case .warning:
            return "exclamationmark.triangle"
        case .alert:
            return "exclamationmark.triangle.fill"
        }
    }

    public var statusSummaryText: String {
        if cameraAuthStatus == .denied || cameraAuthStatus == .restricted {
            return "カメラ未許可"
        }
        if isSystemSuspended {
            return "一時停止中（ロック/スリープ）"
        }
        if isPaused {
            if let remaining = pauseRemainingSeconds {
                return "一時停止中（残り \(Self.formatDuration(TimeInterval(remaining)))）"
            }
            return "一時停止中"
        }
        switch status {
        case .uncalibrated:
            return "未キャリブレーション"
        case .paused:
            return "一時停止中"
        case .away:
            return "離席中"
        case .lookingSideways:
            return "横向き中（除外）"
        case .good:
            return "良い姿勢です"
        case .warning(let issues, _):
            return "注意: \(issues.map(\.label).joined(separator: "・"))"
        case .alert(let issues, _):
            return "崩れ検知: \(issues.map(\.label).joined(separator: "・"))"
        }
    }

    public var statusTintColor: Color {
        if isPaused || isSystemSuspended {
            return .secondary
        }
        switch status {
        case .uncalibrated, .paused, .away, .lookingSideways:
            return .secondary
        case .good:
            return .green
        case .warning:
            return .orange
        case .alert:
            return .red
        }
    }

    private init() {
        let loadedSettings = Self.loadSettings() ?? PostureSettings()
        self.settings = loadedSettings
        self.baseline = Self.loadBaseline()
        self.statsStore = DailyStatsStore(persistence: UserDefaultsStatsPersistence())
        self.stats = self.statsStore.stats
        self.cameraAuthStatus = CameraCaptureService.authorizationStatus()
        self.availableCameras = CameraCaptureService.availableCameras()
        self.launchAtLoginStatus = self.launchAtLoginService.currentStatus()

        self.captureService = CameraCaptureService(
            targetFPS: 3.0,
            onObservation: { observation in
                Task { @MainActor in
                    PostureAppModel.shared.handleObservation(observation)
                }
            },
            onRunningChanged: { running in
                Task { @MainActor in
                    PostureAppModel.shared.isRunningCapture = running
                }
            },
            onError: { message in
                Task { @MainActor in
                    PostureAppModel.shared.lastError = message
                }
            }
        )

        if baseline == nil {
            status = .uncalibrated
        }
        self.alertController.onLoosenTolerance = { [weak self] in
            self?.adjustToleranceFromAlert(by: PostureSettings.quickToleranceStep)
        }
        self.alertController.onTightenTolerance = { [weak self] in
            self?.adjustToleranceFromAlert(by: -PostureSettings.quickToleranceStep)
        }
        self.alertController.onRecalibrate = { [weak self] in
            guard let self else { return }
            self.testAlertTask?.cancel()
            self.isTestAlertActive = false
            self.showCalibrationInHUD = true
            self.startCalibration()
        }
        self.alertController.onTimedPause = { [weak self] in
            guard let self else { return }
            self.testAlertTask?.cancel()
            self.isTestAlertActive = false
            self.pause(minutes: self.settings.clampedQuickPauseMinutes)
        }
        self.alertController.onIndefinitePause = { [weak self] in
            guard let self else { return }
            self.testAlertTask?.cancel()
            self.isTestAlertActive = false
            self.pause(minutes: nil)
        }
        self.alertController.onCancelCalibration = { [weak self] in
            self?.cancelCalibration()
        }
        syncMenuBarIcon()
    }

    public func openPreviewWindow() {
        onOpenPreviewWindow?()
    }

    public func refreshLaunchAtLoginStatus() {
        launchAtLoginStatus = launchAtLoginService.currentStatus()
        if launchAtLoginStatus == .enabled {
            launchAtLoginError = nil
        }
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            launchAtLoginStatus = try launchAtLoginService.setEnabled(enabled)
            launchAtLoginError = nil
        } catch {
            launchAtLoginStatus = launchAtLoginService.currentStatus()
            launchAtLoginError = "自動起動の変更に失敗しました（\(error.localizedDescription)）。システム設定の「ログイン項目」から変更してください。"
        }
    }

    public func openLoginItemsSettings() {
        launchAtLoginService.openSystemSettings()
    }

    public func setPreviewWindowVisible(_ visible: Bool) {
        guard isPreviewWindowVisible != visible else { return }
        isPreviewWindowVisible = visible
        if !visible && !isCapturingCalibration {
            latestObservation = nil
        }
        updateCaptureState()
    }

    public func startLifecycleIfNeeded() {
        guard !hasStartedLifecycle else { return }
        hasStartedLifecycle = true

        registerSystemObservers()
        refreshCameraStatus()

        if cameraAuthStatus == .notDetermined {
            Task {
                await requestCameraAccess()
            }
        } else {
            updateCaptureState()
        }
    }

    public func refreshCameraStatus() {
        cameraAuthStatus = CameraCaptureService.authorizationStatus()
        availableCameras = CameraCaptureService.availableCameras()
        syncMenuBarIcon()
    }

    public func requestCameraAccess() async {
        let granted = await CameraCaptureService.requestAccess()
        cameraAuthStatus = granted ? .authorized : CameraCaptureService.authorizationStatus()
        availableCameras = CameraCaptureService.availableCameras()
        syncMenuBarIcon()
        updateCaptureState()
    }

    public func openCameraSettings() {
        CameraCaptureService.openCameraPrivacySettings()
    }

    public func pause(minutes: Int?) {
        isPaused = true
        pauseTimer?.invalidate()
        pauseTimer = nil
        lastTickDate = nil
        if idleStartDate == nil {
            idleStartDate = Date()
        }

        if let minutes, minutes > 0 {
            let until = Date().addingTimeInterval(Double(minutes * 60))
            pauseUntilDate = until
            pauseRemainingSeconds = minutes * 60
            pauseTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.updatePauseCountdown()
                }
            }
        } else {
            pauseUntilDate = nil
            pauseRemainingSeconds = nil
        }

        evaluator.reset()
        status = .paused
        breakdown = .zero
        syncMenuBarIcon()
        if !isTestAlertActive {
            alertController.hide()
        }
        updateCaptureState()
    }

    public func resume() {
        isPaused = false
        pauseUntilDate = nil
        pauseRemainingSeconds = nil
        pauseTimer?.invalidate()
        pauseTimer = nil
        lastTickDate = nil
        applyIdleGapIfNeeded()
        evaluator.reset()
        status = baseline == nil ? .uncalibrated : .good
        breakdown = .zero
        syncMenuBarIcon()
        updateCaptureState()
    }

    public func togglePause() {
        if isPaused {
            resume()
        } else {
            pause(minutes: nil)
        }
    }

    public func startCalibration(withCountdown: Bool = true) {
        calibrationTask?.cancel()
        captureTimeoutTask?.cancel()
        calibrationFailureDismissTask?.cancel()
        isCapturingCalibration = false
        calibrationRecorder.reset()
        if !isPreviewWindowVisible {
            showCalibrationInHUD = true
        }

        if cameraAuthStatus == .notDetermined {
            Task {
                await requestCameraAccess()
                if self.cameraAuthStatus == .authorized {
                    self.startCalibration(withCountdown: withCountdown)
                }
            }
            return
        }

        guard cameraAuthStatus == .authorized else {
            calibrationPhase = .failed(message: "カメラへのアクセスが許可されていません。システム設定から許可してください。")
            scheduleCalibrationFailureAutoDismissIfNeeded()
            syncAlertOverlay()
            return
        }

        if isPaused {
            resume()
        }
        updateCaptureState()

        if !withCountdown {
            calibrationRecorder.reset()
            isCapturingCalibration = true
            calibrationPhase = .capturing(collected: 0, target: targetCalibrationSamples)
            updateCaptureState()
            syncAlertOverlay()

            captureTimeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.8))
                guard let self, !Task.isCancelled, self.isCapturingCalibration else { return }
                self.finalizeCalibration()
            }
            return
        }

        calibrationTask = Task { [weak self] in
            for remaining in stride(from: 3, through: 1, by: -1) {
                guard let self, !Task.isCancelled else { return }
                self.calibrationPhase = .countdown(secondsRemaining: remaining)
                self.updateCaptureState()
                self.syncAlertOverlay()
                try? await Task.sleep(for: .seconds(1))
            }
            guard let self, !Task.isCancelled else { return }

            self.calibrationRecorder.reset()
            self.isCapturingCalibration = true
            self.calibrationPhase = .capturing(collected: 0, target: self.targetCalibrationSamples)
            self.updateCaptureState()
            self.syncAlertOverlay()

            self.captureTimeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.8))
                guard let self, !Task.isCancelled, self.isCapturingCalibration else { return }
                self.finalizeCalibration()
            }
        }
    }

    public func cancelCalibration() {
        calibrationTask?.cancel()
        captureTimeoutTask?.cancel()
        calibrationFailureDismissTask?.cancel()
        isCapturingCalibration = false
        showCalibrationInHUD = false
        calibrationRecorder.reset()
        calibrationPhase = .idle
        updateCaptureState()
        syncAlertOverlay()
    }

    private func adjustToleranceFromAlert(by delta: Double) {
        settings.adjustTolerance(by: delta)
        if isTestAlertActive {
            scheduleTestAlertAutoDismiss()
        }
    }

    private func scheduleTestAlertAutoDismiss() {
        testAlertTask?.cancel()
        testAlertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard let self, !Task.isCancelled else { return }
            self.isTestAlertActive = false
            self.syncAlertOverlay()
        }
    }

    private var alertOptions: AlertPresentationOptions {
        AlertPresentationOptions(
            position: settings.alertPosition,
            size: settings.alertSize,
            style: settings.alertStyle,
            color: settings.alertColor,
            quickPauseMinutes: settings.clampedQuickPauseMinutes,
            tolerancePercent: Int((settings.clampedToleranceMultiplier * 100).rounded())
        )
    }

    public func triggerTestAlert() {
        testAlertTask?.cancel()
        isTestAlertActive = true
        alertController.show(
            issues: [.leaningForward],
            elapsed: settings.clampedGraceSeconds,
            options: alertOptions,
            isTestPreview: true
        )
        playAlertSoundIfEnabled()
        scheduleTestAlertAutoDismiss()
    }

    public func resetTodayStats() {
        statsStore.resetToday(now: Date())
        stats = statsStore.stats
    }

    public func resetWellnessTimers() {
        wellnessTracker.resetAll()
        wellnessProgress = .initial
        syncAlertOverlay()
    }

    public func triggerTestWellnessAlert(_ kind: WellnessReminderKind) {
        testAlertTask?.cancel()
        isTestAlertActive = true
        let sample = WellnessReminder(
            kind: kind,
            startedAt: Date(),
            durationSeconds: kind == .eyeBreak ? 20 : 15,
            elapsedWorkMinutes: kind == .sedentary ? settings.clampedSedentaryMinutes : settings.clampedEyeBreakMinutes
        )
        alertController.show(
            content: .wellness(reminder: sample, remainingSeconds: sample.durationSeconds),
            options: alertOptions,
            isTestPreview: true
        )
        playAlertSoundIfEnabled()
        testAlertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard let self, !Task.isCancelled else { return }
            self.isTestAlertActive = false
            self.syncAlertOverlay()
        }
    }

    public func clearBaseline() {
        baseline = nil
        UserDefaults.standard.removeObject(forKey: Self.baselineKey)
        evaluator.reset()
        status = isPaused ? .paused : .uncalibrated
        breakdown = .zero
        syncMenuBarIcon()
        syncAlertOverlay()
        updateCaptureState()
    }

    public static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return "\(hours)時間\(minutes)分"
        } else if minutes > 0 {
            return "\(minutes)分\(secs)秒"
        } else {
            return "\(secs)秒"
        }
    }

    // MARK: - Private

    private func handleObservation(_ observation: PostureObservation) {
        if isPreviewWindowVisible || isCapturingCalibration {
            latestObservation = observation
        }

        if isCapturingCalibration {
            calibrationRecorder.add(observation)
            let count = calibrationRecorder.sampleCount
            calibrationPhase = .capturing(collected: count, target: targetCalibrationSamples)
            syncAlertOverlay()
            if count >= targetCalibrationSamples {
                finalizeCalibration()
            }
            return
        }

        let result = evaluator.evaluate(
            observation: observation,
            baseline: baseline,
            settings: settings,
            isPaused: isPaused || isSystemSuspended
        )

        if status != result.status {
            status = result.status
            syncMenuBarIcon()
        }
        if breakdown != result.breakdown {
            breakdown = result.breakdown
        }

        let delta: Double
        if let lastTickDate {
            delta = max(0.0, observation.timestamp.timeIntervalSince(lastTickDate))
        } else {
            delta = 1.0 / 3.0
        }
        lastTickDate = observation.timestamp

        statsStore.recordTick(
            status: result.status,
            didTriggerNewAlert: result.didTriggerNewAlert,
            deltaSeconds: delta,
            now: observation.timestamp
        )
        if stats != statsStore.stats {
            stats = statsStore.stats
        }

        var shouldPlaySound = result.didTriggerNewAlert
        if baseline != nil && !isPaused && !isSystemSuspended {
            let nextWellness = wellnessTracker.update(
                isPresent: result.status != .away,
                deltaSeconds: delta,
                settings: settings,
                now: observation.timestamp
            )
            if nextWellness != wellnessProgress {
                wellnessProgress = nextWellness
            }
            if nextWellness.didTriggerNewReminder {
                shouldPlaySound = true
            }
        }

        if shouldPlaySound {
            playAlertSoundIfEnabled()
        }
        syncAlertOverlay()
    }

    private func finalizeCalibration() {
        captureTimeoutTask?.cancel()
        calibrationFailureDismissTask?.cancel()
        isCapturingCalibration = false

        do {
            let newBaseline = try calibrationRecorder.finalize(at: Date())
            baseline = newBaseline
            persistBaseline(newBaseline)
            evaluator.reset()
            lastTickDate = nil
            status = .good
            breakdown = .zero
            calibrationPhase = .succeeded
            syncMenuBarIcon()
            syncAlertOverlay()
            updateCaptureState()

            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.0))
                guard let self else { return }
                if case .succeeded = self.calibrationPhase {
                    self.calibrationPhase = .idle
                    self.showCalibrationInHUD = false
                    self.syncAlertOverlay()
                }
            }
        } catch {
            calibrationPhase = .failed(
                message: "顔が十分に検出できませんでした。明るい場所で正面を向き、もう一度お試しください。"
            )
            scheduleCalibrationFailureAutoDismissIfNeeded()
            syncAlertOverlay()
            updateCaptureState()
        }
    }

    private func scheduleCalibrationFailureAutoDismissIfNeeded() {
        guard showCalibrationInHUD else { return }
        calibrationFailureDismissTask?.cancel()
        calibrationFailureDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4.0))
            guard let self, !Task.isCancelled else { return }
            if case .failed = self.calibrationPhase {
                self.calibrationPhase = .idle
                self.showCalibrationInHUD = false
                self.syncAlertOverlay()
            }
        }
    }

    private func syncMenuBarIcon() {
        let nextSymbol = menuBarSymbolName
        if menuBarIcon.symbolName != nextSymbol {
            menuBarIcon.symbolName = nextSymbol
        }
        let nextLabel = "猫背レーダー: \(statusSummaryText)"
        if menuBarIcon.accessibilityLabel != nextLabel {
            menuBarIcon.accessibilityLabel = nextLabel
        }
    }

    private func refreshVisibleAlert() {
        if isTestAlertActive {
            alertController.show(
                issues: [.leaningForward],
                elapsed: settings.clampedGraceSeconds,
                options: alertOptions,
                isTestPreview: true
            )
            return
        }
        syncAlertOverlay()
    }

    private func playAlertSoundIfEnabled() {
        guard settings.alertSoundEnabled else { return }
        let sound = NSSound(named: NSSound.Name("Pop")) ?? NSSound(named: NSSound.Name("Tink"))
        sound?.play()
    }

    private func syncAlertOverlay() {
        if showCalibrationInHUD && calibrationPhase != .idle {
            alertController.show(
                content: .calibration(phase: calibrationPhase),
                options: alertOptions,
                isTestPreview: false
            )
            return
        }
        if isTestAlertActive {
            return
        }
        if !isPaused && !isSystemSuspended {
            if case .alert(let issues, let elapsed) = status {
                alertController.show(
                    issues: issues,
                    elapsed: elapsed,
                    options: alertOptions,
                    isTestPreview: false
                )
                return
            }
            if let reminder = wellnessProgress.activeReminder {
                alertController.show(
                    content: .wellness(
                        reminder: reminder,
                        remainingSeconds: wellnessProgress.remainingReminderSeconds
                    ),
                    options: alertOptions,
                    isTestPreview: false
                )
                return
            }
        }
        alertController.hide()
    }

    private func applyIdleGapIfNeeded() {
        guard let started = idleStartDate else { return }
        idleStartDate = nil
        let gap = max(0.0, Date().timeIntervalSince(started))
        wellnessTracker.recordIdleGap(seconds: gap)
        wellnessProgress = wellnessTracker.update(
            isPresent: false,
            deltaSeconds: 0,
            settings: settings,
            now: Date()
        )
    }

    private func updatePauseCountdown() {
        guard let until = pauseUntilDate else {
            pauseRemainingSeconds = nil
            return
        }
        let remaining = Int(ceil(until.timeIntervalSinceNow))
        if remaining <= 0 {
            resume()
        } else {
            pauseRemainingSeconds = remaining
            syncMenuBarIcon()
        }
    }

    private var isCalibratingOrCapturing: Bool {
        if isCapturingCalibration { return true }
        if case .countdown = calibrationPhase { return true }
        return false
    }

    private func updateCaptureState() {
        let nextSuspended = isScreenLocked || isSystemSleeping
        if nextSuspended && !isSystemSuspended && idleStartDate == nil {
            idleStartDate = Date()
        } else if !nextSuspended && isSystemSuspended && !isPaused {
            applyIdleGapIfNeeded()
        }
        isSystemSuspended = nextSuspended
        let needsCamera = (baseline != nil) || isPreviewWindowVisible || isCalibratingOrCapturing
        let shouldRun = (cameraAuthStatus == .authorized) && !isPaused && !isSystemSuspended && needsCamera
        syncMenuBarIcon()
        if shouldRun {
            captureService.start(cameraID: settings.selectedCameraID)
        } else {
            lastTickDate = nil
            captureService.stop()
            if !isTestAlertActive {
                alertController.hide()
            }
        }
    }

    private func registerSystemObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let distCenter = DistributedNotificationCenter.default()

        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemSleeping = true
                    self?.updateCaptureState()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemSleeping = true
                    self?.updateCaptureState()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemSleeping = false
                    self?.evaluator.reset()
                    self?.updateCaptureState()
                }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemSleeping = false
                    self?.evaluator.reset()
                    self?.updateCaptureState()
                }
            }
        )

        distributedObservers.append(
            distCenter.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isScreenLocked = true
                    self?.updateCaptureState()
                }
            }
        )
        distributedObservers.append(
            distCenter.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isScreenLocked = false
                    self?.evaluator.reset()
                    self?.updateCaptureState()
                }
            }
        )
    }

    private func persistSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: Self.settingsKey)
    }

    private static func loadSettings() -> PostureSettings? {
        guard let data = UserDefaults.standard.data(forKey: Self.settingsKey) else { return nil }
        return try? JSONDecoder().decode(PostureSettings.self, from: data)
    }

    private func persistBaseline(_ baseline: PostureBaseline) {
        guard let data = try? JSONEncoder().encode(baseline) else { return }
        UserDefaults.standard.set(data, forKey: Self.baselineKey)
    }

    private static func loadBaseline() -> PostureBaseline? {
        guard let data = UserDefaults.standard.data(forKey: Self.baselineKey) else { return nil }
        return try? JSONDecoder().decode(PostureBaseline.self, from: data)
    }
}
