import AppKit
@preconcurrency import AVFoundation
import PostureCore
import SwiftUI

private struct CameraPreviewLayerView: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> PreviewHostView {
        let view = PreviewHostView()
        view.attach(session: session)
        return view
    }

    func updateNSView(_ nsView: PreviewHostView, context: Context) {
        nsView.attach(session: session)
    }

    final class PreviewHostView: NSView {
        private let previewLayer = AVCaptureVideoPreviewLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.cgColor
            previewLayer.videoGravity = .resizeAspect
            layer?.addSublayer(previewLayer)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func attach(session: AVCaptureSession) {
            if previewLayer.session !== session {
                previewLayer.session = session
            }
            if let connection = previewLayer.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }

        override func layout() {
            super.layout()
            previewLayer.frame = bounds
            if let connection = previewLayer.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }
    }
}

private struct PoseOverlayCanvas: View {
    let geometry: OverlayGeometry
    let tintColor: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height

            func mirrored(_ p: NormalizedPoint) -> CGPoint {
                CGPoint(x: (1.0 - p.x) * w, y: (1.0 - p.y) * h)
            }

            if let box = geometry.faceBox {
                let rect = CGRect(
                    x: (1.0 - box.maxX) * w,
                    y: (1.0 - box.maxY) * h,
                    width: box.width * w,
                    height: box.height * h
                )
                let rounded = Path(roundedRect: rect, cornerRadius: 12)
                context.stroke(rounded, with: .color(tintColor.opacity(0.95)), lineWidth: 2.5)
            }

            let left = geometry.leftShoulder.map(mirrored)
            let right = geometry.rightShoulder.map(mirrored)
            let neck = geometry.neck.map(mirrored)
            let nose = geometry.nose.map(mirrored)
            let leftWrist = geometry.leftWrist.map(mirrored)
            let rightWrist = geometry.rightWrist.map(mirrored)

            if let left, let right {
                var shoulderPath = Path()
                shoulderPath.move(to: left)
                shoulderPath.addLine(to: right)
                context.stroke(shoulderPath, with: .color(tintColor.opacity(0.9)), lineWidth: 3)
            }

            if let neck, let nose {
                var spinePath = Path()
                spinePath.move(to: neck)
                spinePath.addLine(to: nose)
                context.stroke(
                    spinePath,
                    with: .color(tintColor.opacity(0.75)),
                    style: StrokeStyle(lineWidth: 2, dash: [5, 4])
                )
            }

            for point in [left, right, neck, nose].compactMap({ $0 }) {
                let dotRect = CGRect(x: point.x - 4.5, y: point.y - 4.5, width: 9, height: 9)
                context.fill(Path(ellipseIn: dotRect), with: .color(.white))
                context.stroke(Path(ellipseIn: dotRect), with: .color(tintColor), lineWidth: 2)
            }

            for wrist in [leftWrist, rightWrist].compactMap({ $0 }) {
                let dotRect = CGRect(x: wrist.x - 5, y: wrist.y - 5, width: 10, height: 10)
                context.fill(Path(ellipseIn: dotRect), with: .color(Color.yellow.opacity(0.95)))
                context.stroke(Path(ellipseIn: dotRect), with: .color(.black.opacity(0.6)), lineWidth: 1.5)
            }
        }
        .allowsHitTesting(false)
    }
}

public struct CalibrationPreviewWindow: View {
    @ObservedObject var model: PostureAppModel

    public init(model: PostureAppModel) {
        self.model = model
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 18) {
            previewColumn
            settingsColumn
        }
        .padding(18)
        .frame(minWidth: 790, minHeight: 500)
        .onAppear {
            model.refreshCameraStatus()
            model.refreshLaunchAtLoginStatus()
        }
    }

    private var previewColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                if model.cameraAuthStatus == .authorized && !model.isPaused && !model.isSystemSuspended {
                    CameraPreviewLayerView(session: model.previewSession)
                    if let overlay = model.latestObservation?.overlayPoints {
                        PoseOverlayCanvas(
                            geometry: overlay,
                            tintColor: model.statusTintColor == .secondary ? .cyan : model.statusTintColor
                        )
                    }
                } else {
                    cameraPlaceholder
                }

                calibrationOverlay
            }
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
            .frame(maxWidth: 460)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Button {
                    model.startCalibration(withCountdown: false)
                } label: {
                    Label("良い姿勢を登録", systemImage: "scope")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isCalibrating)

                Button(model.isPaused ? "監視を再開" : "一時停止") {
                    model.togglePause()
                }
                .controlSize(.large)
            }

            HStack(spacing: 12) {
                Label(model.statusSummaryText, systemImage: model.menuBarSymbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(model.statusTintColor)
                Spacer()
                if let baseline = model.baseline {
                    Text("登録済み（\(baseline.sampleCount)フレーム平均）")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Text("このウィンドウを閉じてもメニューバーから常駐監視を続けます（再度アプリを開くとこの画面を表示できます）。")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
    }

    private var isCalibrating: Bool {
        switch model.calibrationPhase {
        case .countdown, .capturing: return true
        default: return false
        }
    }

    private var cameraPlaceholder: some View {
        ZStack {
            Color.black.opacity(0.82)
            VStack(spacing: 10) {
                if model.cameraAuthStatus == .denied || model.cameraAuthStatus == .restricted {
                    Image(systemName: "video.slash.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.orange)
                    Text("カメラへのアクセスが許可されていません")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Button("システム設定を開く") {
                        model.openCameraSettings()
                    }
                    .buttonStyle(.borderedProminent)
                } else if model.isPaused || model.isSystemSuspended {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("カメラを一時停止中です")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Button("監視を再開して表示") {
                        model.resume()
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    ProgressView()
                        .tint(.white)
                    Text("カメラを準備中...")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding()
        }
    }

    @ViewBuilder
    private var calibrationOverlay: some View {
        switch model.calibrationPhase {
        case .idle:
            EmptyView()
        case .countdown(let remaining):
            ZStack {
                Color.black.opacity(0.42)
                VStack(spacing: 8) {
                    Text("\(remaining)")
                        .font(.system(size: 64, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("背筋を伸ばして正面を見てください")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white)
                }
            }
        case .capturing(let collected, let target):
            ZStack {
                Color.accentColor.opacity(0.22)
                VStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                        .controlSize(.large)
                    Text("登録中... (\(collected)/\(target))")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        case .succeeded:
            ZStack {
                Color.green.opacity(0.32)
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(.white)
                    Text("良い姿勢を登録しました！")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
        case .failed(let message):
            ZStack {
                Color.black.opacity(0.65)
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button("閉じる") {
                        model.cancelCalibration()
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    private var settingsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GroupBox("検知する項目") {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("前屈み（顔の接近・うつむき）", isOn: $model.settings.detectForwardLean)
                        Toggle("猫背（頭の沈み込み・頭肩比）", isOn: $model.settings.detectSlouching)
                        Toggle("首・肩の傾き", isOn: $model.settings.detectTilt)
                        Toggle("頬杖・顔への手つき", isOn: $model.settings.detectChinRest)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("休憩リマインダー") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle("座りっぱなし通知", isOn: $model.settings.detectSedentary)
                            Spacer()
                            Picker("間隔", selection: $model.settings.sedentaryMinutes) {
                                ForEach(PostureSettings.sedentaryMinuteOptions, id: \.self) { min in
                                    Text("\(min)分").tag(min)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 72)
                            .disabled(!model.settings.detectSedentary)
                        }

                        HStack {
                            Toggle("目の休憩（20-20-20）", isOn: $model.settings.detectEyeBreak)
                            Spacer()
                            Picker("間隔", selection: $model.settings.eyeBreakMinutes) {
                                ForEach(PostureSettings.eyeBreakMinuteOptions, id: \.self) { min in
                                    Text("\(min)分").tag(min)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 72)
                            .disabled(!model.settings.detectEyeBreak)
                        }

                        HStack {
                            Text("連続: 座り \(Int(model.wellnessProgress.seatedSeconds / 60))分 / 目 \(Int(model.wellnessProgress.eyeWorkSeconds / 60))分")
                                .font(.system(size: 10).monospacedDigit())
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("リセット") {
                                model.resetWellnessTimers()
                            }
                            .controlSize(.mini)
                        }

                        HStack(spacing: 6) {
                            Button("座りテスト") {
                                model.triggerTestWellnessAlert(.sedentary)
                            }
                            .controlSize(.small)
                            Button("目テスト") {
                                model.triggerTestWellnessAlert(.eyeBreak)
                            }
                            .controlSize(.small)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("アラートの見た目") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("目立たせ方", selection: $model.settings.alertStyle) {
                            ForEach(AlertStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("大きさ")
                                .font(.system(size: 12))
                            Picker("大きさ", selection: $model.settings.alertSize) {
                                ForEach(AlertSizePreset.allCases) { size in
                                    Text(size.displayName).tag(size)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        Picker("表示場所", selection: $model.settings.alertPosition) {
                            ForEach(AlertPosition.allCases) { position in
                                Text(position.displayName).tag(position)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("色")
                                    .font(.system(size: 12))
                                Spacer()
                                Text(model.settings.alertColor.displayName)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            HStack(spacing: 8) {
                                ForEach(AlertColorPreset.allCases) { preset in
                                    let selected = model.settings.alertColor == preset
                                    Button {
                                        model.settings.alertColor = preset
                                    } label: {
                                        ZStack {
                                            Circle()
                                                .fill(preset.accentColor)
                                                .frame(width: 24, height: 24)
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(preset.vividForegroundColor)
                                            }
                                        }
                                        .padding(2)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(selected ? Color.primary.opacity(0.65) : Color.clear, lineWidth: 1.5)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help(preset.displayName)
                                    .accessibilityLabel(preset.displayName)
                                }
                            }
                        }

                        Picker("一時停止ボタンの時間", selection: $model.settings.quickPauseMinutes) {
                            ForEach(PostureSettings.quickPauseMinuteOptions, id: \.self) { min in
                                Text("\(min)分").tag(min)
                            }
                        }

                        Toggle("アラート時に音を鳴らす", isOn: $model.settings.alertSoundEnabled)

                        Button {
                            model.triggerTestAlert()
                        } label: {
                            Label("アラート表示をテスト", systemImage: "bell.badge")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("感度と猶予時間") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("判定感度", selection: Binding(
                            get: { model.settings.sensitivity },
                            set: { model.settings.applySensitivityPreset($0) }
                        )) {
                            ForEach(SensitivityPreset.allCases) { preset in
                                Text(preset.displayName).tag(preset)
                            }
                        }
                        .pickerStyle(.segmented)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("姿勢の許容幅（微調整）")
                                    .font(.system(size: 12))
                                Spacer()
                                Text("\(Int((model.settings.clampedToleranceMultiplier * 100).rounded()))%")
                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            }
                            Slider(
                                value: $model.settings.toleranceMultiplier,
                                in: PostureSettings.minToleranceMultiplier...PostureSettings.maxToleranceMultiplier,
                                step: 0.05
                            )
                            Text("数値が大きいほど、少し姿勢を変えても反応しにくくなります。")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("アラートまでの猶予秒数")
                                    .font(.system(size: 12))
                                Spacer()
                                Text("\(Int(model.settings.clampedGraceSeconds.rounded()))秒")
                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            }
                            Slider(
                                value: $model.settings.graceSeconds,
                                in: PostureSettings.minGraceSeconds...PostureSettings.maxGraceSeconds,
                                step: 1
                            )
                            Text("一瞬うなずいたり水を飲んだりする動きは無視されます。")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 3) {
                            Toggle("一時動作を除外（鼻かみ・飲食など）", isOn: $model.settings.ignoreWhileMoving)
                                .font(.system(size: 12))
                            Text("頭や手が動いている間や顔が隠れている間は通知せず、静止した姿勢崩れだけを検知します。")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Toggle("横を見ている間は除外（サブモニター等）", isOn: $model.settings.ignoreWhileLookingSideways)
                                .font(.system(size: 12))
                            Text("正面から左右に大きく顔を向けている間は姿勢アラートと集計から除外します。")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(6)
                }

                GroupBox("カメラ") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("使用カメラ", selection: Binding(
                            get: { model.settings.selectedCameraID ?? "" },
                            set: { model.settings.selectedCameraID = $0.isEmpty ? nil : $0 }
                        )) {
                            Text("自動（内蔵カメラ優先）").tag("")
                            ForEach(model.availableCameras) { cam in
                                Text(cam.name).tag(cam.id)
                            }
                        }
                        Text("映像は1秒に3回だけ解析し、保存や外部送信は一切行いません。")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .padding(6)
                }

                GroupBox("アプリの表示・起動") {
                    VStack(alignment: .leading, spacing: 6) {
                        VStack(alignment: .leading, spacing: 3) {
                            Toggle("Dock と Command+Tab に表示", isOn: $model.settings.showInDock)
                                .toggleStyle(.checkbox)
                            Text("オフにするとメニューバー常駐のみになります。macOSの仕様上、DockとCommand+Tabの表示は連動します。")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        Divider()
                            .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 4) {
                            Toggle("Mac 起動時に自動で実行", isOn: Binding(
                                get: { model.isLaunchAtLoginEnabled },
                                set: { model.setLaunchAtLogin($0) }
                            ))
                            .toggleStyle(.checkbox)
                            .disabled(model.launchAtLoginStatus == .unavailable)

                            if model.launchAtLoginStatus == .requiresApproval {
                                Text("システム設定の「ログイン項目」で許可すると有効になります。")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.orange)
                                Button("ログイン項目を開く") {
                                    model.openLoginItemsSettings()
                                }
                                .controlSize(.small)
                            } else if model.launchAtLoginStatus == .unavailable {
                                Text("アプリ（/Applications/PostureRadar.app）として起動しているときに設定できます。")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            } else if model.launchAtLoginStatus == .enabled {
                                Text("次回 Mac にログインすると自動で姿勢監視を開始します（登録済みなら裏で静かに起動します）。")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("オンにすると Mac の起動時に自動で立ち上がります。")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }

                            if let launchAtLoginError = model.launchAtLoginError {
                                Text(launchAtLoginError)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.orange)
                                Button("ログイン項目を開く") {
                                    model.openLoginItemsSettings()
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("管理") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("今日の記録")
                                    .font(.system(size: 11, weight: .medium))
                                Text("良い姿勢率: \(model.stats.goodRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "--") / 監視: \(PostureAppModel.formatDuration(model.stats.totalMonitoredSeconds))")
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("リセット", role: .destructive) {
                                model.resetTodayStats()
                            }
                            .controlSize(.small)
                        }

                        if model.baseline != nil {
                            Button("登録した基準を削除") {
                                model.clearBaseline()
                            }
                            .controlSize(.small)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(6)
                }
            }
        }
        .frame(width: 300)
    }
}
