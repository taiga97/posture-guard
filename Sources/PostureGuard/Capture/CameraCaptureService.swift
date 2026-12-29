@preconcurrency import AVFoundation
import AppKit
import Foundation
import PostureCore
import QuartzCore

public struct CameraDeviceInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// AVFoundation で軽量サイズ（640x480）のカメラ映像を取得し、3 FPS に間引いて Vision 解析へ渡すサービス。
/// 内部の可変状態は専用シリアルキュー `captureQueue` 上でのみアクセスするため `@unchecked Sendable` としている。
public final class CameraCaptureService: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    public let session = AVCaptureSession()

    private let captureQueue = DispatchQueue(
        label: "com.local.posture-guard.capture",
        qos: .utility
    )
    private let videoOutput = AVCaptureVideoDataOutput()
    private let analysisInterval: CFTimeInterval
    private var lastAnalysisTime: CFTimeInterval = 0
    private var isConfigured = false
    private var currentDeviceID: String?

    private let onObservation: @Sendable (PostureObservation) -> Void
    private let onRunningChanged: @Sendable (Bool) -> Void
    private let onError: @Sendable (String?) -> Void

    public init(
        targetFPS: Double = 3.0,
        onObservation: @escaping @Sendable (PostureObservation) -> Void,
        onRunningChanged: @escaping @Sendable (Bool) -> Void,
        onError: @escaping @Sendable (String?) -> Void
    ) {
        self.analysisInterval = 1.0 / max(targetFPS, 0.5)
        self.onObservation = onObservation
        self.onRunningChanged = onRunningChanged
        self.onError = onError
        super.init()
    }

    public static func authorizationStatus() -> AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    public static func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }

    public static func openCameraPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    public static func availableCameras() -> [CameraDeviceInfo] {
        var deviceTypes: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
        if #available(macOS 14.0, *) {
            deviceTypes.append(.continuityCamera)
        }
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices.map { CameraDeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
    }

    public func start(cameraID: String?) {
        captureQueue.async { [weak self] in
            guard let self else { return }
            self.configureIfNeeded(cameraID: cameraID)
            guard self.isConfigured else { return }
            if !self.session.isRunning {
                self.lastAnalysisTime = 0
                self.session.startRunning()
                self.onRunningChanged(self.session.isRunning)
            }
        }
    }

    public func stop() {
        captureQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
                self.onRunningChanged(false)
            }
        }
    }

    public func selectCamera(id: String?) {
        captureQueue.async { [weak self] in
            guard let self else { return }
            guard id != self.currentDeviceID else { return }
            self.reconfigureInput(cameraID: id)
        }
    }

    private func resolveDevice(cameraID: String?) -> AVCaptureDevice? {
        if let cameraID, let device = AVCaptureDevice(uniqueID: cameraID) {
            return device
        }
        if let builtIn = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified) {
            return builtIn
        }
        return AVCaptureDevice.default(for: .video)
    }

    private func configureIfNeeded(cameraID: String?) {
        if isConfigured {
            if cameraID != currentDeviceID {
                reconfigureInput(cameraID: cameraID)
            }
            return
        }

        guard let device = resolveDevice(cameraID: cameraID) else {
            onError("利用可能なカメラが見つかりません。")
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)

            session.beginConfiguration()
            session.sessionPreset = .vga640x480

            if session.canAddInput(input) {
                session.addInput(input)
                currentDeviceID = device.uniqueID
            } else {
                session.commitConfiguration()
                onError("カメラ入力を追加できませんでした。")
                return
            }

            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            videoOutput.setSampleBufferDelegate(self, queue: captureQueue)

            if session.canAddOutput(videoOutput) {
                session.addOutput(videoOutput)
            } else {
                session.commitConfiguration()
                onError("カメラ出力を設定できませんでした。")
                return
            }

            session.commitConfiguration()
            isConfigured = true
            onError(nil)
        } catch {
            onError("カメラの初期化に失敗しました: \(error.localizedDescription)")
        }
    }

    private func reconfigureInput(cameraID: String?) {
        guard isConfigured else {
            configureIfNeeded(cameraID: cameraID)
            return
        }
        guard let device = resolveDevice(cameraID: cameraID) else {
            onError("選択したカメラが見つかりません。")
            return
        }

        do {
            let newInput = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            for existingInput in session.inputs {
                session.removeInput(existingInput)
            }
            if session.canAddInput(newInput) {
                session.addInput(newInput)
                currentDeviceID = device.uniqueID
                onError(nil)
            } else {
                onError("カメラを切り替えできませんでした。")
            }
            session.commitConfiguration()
        } catch {
            onError("カメラの切り替えに失敗しました: \(error.localizedDescription)")
        }
    }

    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

    public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let nowMonotonic = CACurrentMediaTime()
        guard nowMonotonic - lastAnalysisTime >= analysisInterval else {
            return
        }
        lastAnalysisTime = nowMonotonic

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let observation = VisionPoseAnalyzer.analyze(pixelBuffer: pixelBuffer, timestamp: Date())
        onObservation(observation)
    }
}
