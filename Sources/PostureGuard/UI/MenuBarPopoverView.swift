import AppKit
import PostureCore
import SwiftUI

public struct MenuBarPopoverView: View {
    @ObservedObject var model: PostureAppModel

    public init(model: PostureAppModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            if model.cameraAuthStatus == .denied || model.cameraAuthStatus == .restricted {
                permissionBanner
            } else if let error = model.lastError {
                errorBanner(message: error)
            } else if model.baseline == nil {
                uncalibratedBanner
            }

            if case .countdown(let remaining) = model.calibrationPhase {
                calibrationProgressBanner(text: "良い姿勢のままキープ... \(remaining)")
            } else if case .capturing(let collected, let target) = model.calibrationPhase {
                calibrationProgressBanner(text: "基準を登録中... (\(collected)/\(target))")
            } else if case .succeeded = model.calibrationPhase {
                calibrationSuccessBanner
            } else if case .failed(let message) = model.calibrationPhase {
                errorBanner(message: message)
            }

            statsCard

            if model.settings.detectSedentary || model.settings.detectEyeBreak {
                wellnessStatusRow
            }

            metricsSection

            Divider()

            actionsSection

            Divider()

            quickSettingsSection

            Divider()

            footerSection
        }
        .padding(14)
        .frame(width: 320)
        .onAppear {
            model.refreshLaunchAtLoginStatus()
        }
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("猫背レーダー")
                    .font(.system(size: 14, weight: .bold))
                HStack(spacing: 5) {
                    Circle()
                        .fill(model.statusTintColor)
                        .frame(width: 7, height: 7)
                    Text(model.statusSummaryText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button {
                model.togglePause()
            } label: {
                Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.bordered)
            .help(model.isPaused ? "監視を再開" : "監視を一時停止")
        }
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("カメラへのアクセスが必要です", systemImage: "video.slash.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)
            Text("システム設定 → プライバシーとセキュリティ → カメラ で 猫背レーダー を許可してください。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("システム設定を開く") {
                model.openCameraSettings()
            }
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.12)))
    }

    private var uncalibratedBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("まず良い姿勢を登録しましょう", systemImage: "scope")
                .font(.system(size: 12, weight: .semibold))
            Text("背筋を伸ばした状態でボタンを押すと、3秒後に基準を記憶します。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("良い姿勢を登録") {
                model.startCalibration()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.10)))
    }

    private func calibrationProgressBanner(text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(text)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Button("中止") {
                model.cancelCalibration()
            }
            .controlSize(.mini)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.accentColor.opacity(0.12)))
    }

    private var calibrationSuccessBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("良い姿勢を登録しました")
                .font(.system(size: 12, weight: .medium))
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.green.opacity(0.12)))
    }

    private func errorBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
                .font(.system(size: 12))
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.red.opacity(0.10)))
    }

    private var statsCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.10), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: CGFloat(model.stats.goodRate ?? 0))
                    .stroke(scoreRingColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.35), value: model.stats.goodRate ?? 0)
                VStack(spacing: 0) {
                    Text(model.stats.goodRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "--")
                        .font(.system(size: 14, weight: .bold).monospacedDigit())
                }
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 4) {
                Text("今日の良い姿勢率")
                    .font(.system(size: 12, weight: .semibold))
                HStack(spacing: 12) {
                    statMini(label: "監視時間", value: PostureAppModel.formatDuration(model.stats.totalMonitoredSeconds))
                    statMini(label: "アラート", value: "\(model.stats.alertCount)回")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
    }

    private var scoreRingColor: Color {
        guard let rate = model.stats.goodRate else { return .secondary }
        if rate >= 0.8 { return .green }
        if rate >= 0.6 { return .orange }
        return .red
    }

    private func statMini(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
        }
    }

    private var wellnessStatusRow: some View {
        HStack(spacing: 8) {
            if model.settings.detectSedentary {
                Label(
                    "座り \(Int(model.wellnessProgress.seatedSeconds / 60))/\(model.settings.clampedSedentaryMinutes)分",
                    systemImage: "figure.walk"
                )
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
            }
            if model.settings.detectEyeBreak {
                Label(
                    "目 \(Int(model.wellnessProgress.eyeWorkSeconds / 60))/\(model.settings.clampedEyeBreakMinutes)分",
                    systemImage: "eye"
                )
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.resetWellnessTimers()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 10))
            }
            .buttonStyle(.borderless)
            .help("休憩カウントをリセット")
        }
        .padding(.horizontal, 4)
    }

    private var metricsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("リアルタイム指標")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            metricBar(title: "前屈み", score: model.breakdown.forwardLeanScore, enabled: model.settings.detectForwardLean)
            metricBar(title: "猫背", score: model.breakdown.slouchScore, enabled: model.settings.detectSlouching)
            metricBar(title: "首・肩の傾き", score: model.breakdown.tiltScore, enabled: model.settings.detectTilt)
            metricBar(title: "頬杖・手つき", score: model.breakdown.chinRestScore, enabled: model.settings.detectChinRest)
        }
    }

    private func metricBar(title: String, score: Double, enabled: Bool) -> some View {
        let clamped = min(max(score, 0.0), 1.3) / 1.3
        let barColor: Color = {
            if !enabled { return .secondary.opacity(0.25) }
            if score >= 1.0 { return .red }
            if score >= 0.7 { return .orange }
            return .green
        }()

        return HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(enabled ? .primary : .tertiary)
                .frame(width: 78, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(barColor)
                        .frame(width: geo.size.width * CGFloat(enabled ? clamped : 0))
                        .animation(.easeOut(duration: 0.2), value: clamped)
                    // しきい値 1.0 の位置マーカー
                    Rectangle()
                        .fill(Color.primary.opacity(0.35))
                        .frame(width: 1)
                        .offset(x: geo.size.width * CGFloat(1.0 / 1.3))
                }
            }
            .frame(height: 7)

            Text(enabled ? String(format: "%3d%%", Int(min(score * 100, 199).rounded())) : "OFF")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
        }
    }

    private var actionsSection: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Button {
                    model.startCalibration()
                } label: {
                    Label("良い姿勢を登録", systemImage: "scope")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.regular)

                Menu {
                    if model.isPaused {
                        Button("監視を再開") { model.resume() }
                    } else {
                        let durations = Array(Set([model.settings.clampedQuickPauseMinutes, 15, 30, 60])).sorted()
                        ForEach(durations, id: \.self) { minutes in
                            Button(minutes == 60 ? "1時間お休み" : "\(minutes)分お休み") {
                                model.pause(minutes: minutes)
                            }
                        }
                        Divider()
                        Button("再開まで一時停止") { model.pause(minutes: nil) }
                    }
                } label: {
                    Label(model.isPaused ? "再開" : "一時停止", systemImage: model.isPaused ? "play.circle" : "moon.zzz")
                }
                .fixedSize()
            }

            Button {
                model.openPreviewWindow()
            } label: {
                Label("プレビュー・詳細設定を開く", systemImage: "camera.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.regular)
        }
    }

    private var quickSettingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("感度")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("感度", selection: Binding(
                    get: { model.settings.sensitivity },
                    set: { model.settings.applySensitivityPreset($0) }
                )) {
                    ForEach(SensitivityPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 224)
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("許容幅")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int((model.settings.clampedToleranceMultiplier * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                }
                Slider(
                    value: $model.settings.toleranceMultiplier,
                    in: PostureSettings.minToleranceMultiplier...PostureSettings.maxToleranceMultiplier,
                    step: 0.05
                )
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("アラートまでの猶予")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(model.settings.clampedGraceSeconds.rounded()))秒")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                }
                Slider(
                    value: $model.settings.graceSeconds,
                    in: PostureSettings.minGraceSeconds...PostureSettings.maxGraceSeconds,
                    step: 1
                )
                .controlSize(.small)
            }

            Toggle("一時動作を除外（鼻かみ等）", isOn: $model.settings.ignoreWhileMoving)
                .font(.system(size: 11))
                .controlSize(.small)

            Toggle("横向き中を除外", isOn: $model.settings.ignoreWhileLookingSideways)
                .font(.system(size: 11))
                .controlSize(.small)

            Toggle("Dock と Command+Tab に表示", isOn: $model.settings.showInDock)
                .toggleStyle(.checkbox)
                .font(.system(size: 11))
                .controlSize(.small)

            Toggle("Mac 起動時に自動で実行", isOn: Binding(
                get: { model.isLaunchAtLoginEnabled },
                set: { model.setLaunchAtLogin($0) }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 11))
            .controlSize(.small)
            .disabled(model.launchAtLoginStatus == .unavailable)

            if model.launchAtLoginStatus == .requiresApproval || model.launchAtLoginError != nil {
                Button("ログイン項目を開く") {
                    model.openLoginItemsSettings()
                }
                .controlSize(.mini)
            }

            VStack(spacing: 5) {
                HStack {
                    Text("アラート強調")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("目立たせ方", selection: $model.settings.alertStyle) {
                        ForEach(AlertStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }

                HStack(spacing: 6) {
                    Text("大きさ・場所")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("大きさ", selection: $model.settings.alertSize) {
                        ForEach(AlertSizePreset.allCases) { size in
                            Text(size.displayName).tag(size)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()

                    Picker("表示場所", selection: $model.settings.alertPosition) {
                        ForEach(AlertPosition.allCases) { position in
                            Text(position.displayName).tag(position)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }

                HStack(spacing: 6) {
                    Text("色")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    ForEach(AlertColorPreset.allCases) { preset in
                        let selected = model.settings.alertColor == preset
                        Button {
                            model.settings.alertColor = preset
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(preset.accentColor)
                                    .frame(width: 18, height: 18)
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(preset.vividForegroundColor)
                                }
                            }
                            .padding(1.5)
                            .overlay(
                                Circle()
                                    .strokeBorder(selected ? Color.primary.opacity(0.65) : Color.clear, lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(.plain)
                        .help(preset.displayName)
                        .accessibilityLabel(preset.displayName)
                    }
                }
            }
        }
    }

    private var footerSection: some View {
        HStack {
            Text("完全ローカル処理・録画保存なし")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Spacer()
            Button("終了") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
    }
}
