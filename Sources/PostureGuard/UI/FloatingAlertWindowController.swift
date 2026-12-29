import AppKit
import PostureCore
import SwiftUI

public extension AlertColorPreset {
    var accentColor: Color {
        switch self {
        case .red: return Color(red: 0.94, green: 0.25, blue: 0.22)
        case .orange: return Color(red: 0.96, green: 0.46, blue: 0.14)
        case .yellow: return Color(red: 0.96, green: 0.78, blue: 0.12)
        case .green: return Color(red: 0.14, green: 0.70, blue: 0.40)
        case .blue: return Color(red: 0.16, green: 0.50, blue: 0.94)
        case .purple: return Color(red: 0.58, green: 0.30, blue: 0.92)
        case .pink: return Color(red: 0.92, green: 0.28, blue: 0.58)
        }
    }

    var vividGradientColors: [Color] {
        switch self {
        case .red:
            return [Color(red: 0.92, green: 0.20, blue: 0.20), Color(red: 0.84, green: 0.32, blue: 0.14)]
        case .orange:
            return [Color(red: 0.96, green: 0.42, blue: 0.12), Color(red: 0.90, green: 0.28, blue: 0.14)]
        case .yellow:
            return [Color(red: 0.99, green: 0.84, blue: 0.18), Color(red: 0.96, green: 0.70, blue: 0.08)]
        case .green:
            return [Color(red: 0.12, green: 0.72, blue: 0.42), Color(red: 0.06, green: 0.54, blue: 0.36)]
        case .blue:
            return [Color(red: 0.14, green: 0.50, blue: 0.96), Color(red: 0.12, green: 0.34, blue: 0.84)]
        case .purple:
            return [Color(red: 0.60, green: 0.28, blue: 0.94), Color(red: 0.42, green: 0.18, blue: 0.82)]
        case .pink:
            return [Color(red: 0.94, green: 0.26, blue: 0.58), Color(red: 0.80, green: 0.16, blue: 0.48)]
        }
    }

    var vividForegroundColor: Color {
        switch self {
        case .yellow:
            return Color(red: 0.14, green: 0.11, blue: 0.04)
        default:
            return .white
        }
    }

    var vividSecondaryForegroundColor: Color {
        switch self {
        case .yellow:
            return Color(red: 0.20, green: 0.16, blue: 0.06).opacity(0.86)
        default:
            return Color.white.opacity(0.92)
        }
    }

    var vividBadgeBackground: Color {
        switch self {
        case .yellow:
            return Color(red: 0.14, green: 0.11, blue: 0.04).opacity(0.14)
        default:
            return Color.white.opacity(0.22)
        }
    }

    var vividBorderColor: Color {
        switch self {
        case .yellow:
            return Color(red: 0.28, green: 0.22, blue: 0.06).opacity(0.42)
        default:
            return Color.white.opacity(0.72)
        }
    }
}

public struct AlertPresentationOptions: Equatable, Sendable {
    public let position: AlertPosition
    public let size: AlertSizePreset
    public let style: AlertStyle
    public let color: AlertColorPreset
    public let quickPauseMinutes: Int
    public let tolerancePercent: Int

    public init(
        position: AlertPosition = .topCenter,
        size: AlertSizePreset = .standard,
        style: AlertStyle = .subtle,
        color: AlertColorPreset = .red,
        quickPauseMinutes: Int = 10,
        tolerancePercent: Int = 100
    ) {
        self.position = position
        self.size = size
        self.style = style
        self.color = color
        self.quickPauseMinutes = quickPauseMinutes
        self.tolerancePercent = tolerancePercent
    }
}

private final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

private enum AlertActionButtonKind {
    case loosenTolerance
    case tightenTolerance
    case recalibrate
    case timedPause
    case indefinitePause
    case cancelCalibration
}

public enum AlertBannerContent: Equatable, Sendable {
    case posture(issues: [PostureIssueKind], elapsed: TimeInterval)
    case wellness(reminder: WellnessReminder, remainingSeconds: TimeInterval)
    case calibration(phase: CalibrationPhase)
}

private struct FloatingAlertPayload: Equatable {
    let content: AlertBannerContent
    let options: AlertPresentationOptions
    let isTestPreview: Bool
}

private struct AlertSizeMetrics {
    let width: CGFloat
    let padH: CGFloat
    let padV: CGFloat
    let iconCircle: CGFloat
    let iconFont: CGFloat
    let titleFont: CGFloat
    let secondaryFont: CGFloat
    let hintFont: CGFloat
    let badgeFont: CGFloat
    let badgePadH: CGFloat
    let badgePadV: CGFloat
    let cornerRadius: CGFloat
    let spacing: CGFloat
    let outerPadding: CGFloat

    init(preset: AlertSizePreset) {
        switch preset {
        case .compact:
            self.width = 370
            self.padH = 12
            self.padV = 9
            self.iconCircle = 30
            self.iconFont = 14
            self.titleFont = 13
            self.secondaryFont = 10
            self.hintFont = 11
            self.badgeFont = 10
            self.badgePadH = 8
            self.badgePadV = 3
            self.cornerRadius = 14
            self.spacing = 10
            self.outerPadding = 10
        case .standard:
            self.width = 450
            self.padH = 16
            self.padV = 12
            self.iconCircle = 38
            self.iconFont = 18
            self.titleFont = 14
            self.secondaryFont = 11
            self.hintFont = 12
            self.badgeFont = 11
            self.badgePadH = 9
            self.badgePadV = 4
            self.cornerRadius = 18
            self.spacing = 12
            self.outerPadding = 12
        case .large:
            self.width = 570
            self.padH = 20
            self.padV = 16
            self.iconCircle = 48
            self.iconFont = 22
            self.titleFont = 18
            self.secondaryFont = 13
            self.hintFont = 14
            self.badgeFont = 12
            self.badgePadH = 11
            self.badgePadV = 5
            self.cornerRadius = 22
            self.spacing = 14
            self.outerPadding = 16
        case .extraLarge:
            self.width = 700
            self.padH = 26
            self.padV = 22
            self.iconCircle = 58
            self.iconFont = 28
            self.titleFont = 24
            self.secondaryFont = 15
            self.hintFont = 16
            self.badgeFont = 14
            self.badgePadH = 14
            self.badgePadV = 6
            self.cornerRadius = 26
            self.spacing = 18
            self.outerPadding = 20
        }
    }
}

private struct FloatingAlertView: View {
    let payload: FloatingAlertPayload
    let onLoosenTolerance: () -> Void
    let onTightenTolerance: () -> Void
    let onRecalibrate: () -> Void
    let onTimedPause: () -> Void
    let onIndefinitePause: () -> Void
    let onCancelCalibration: () -> Void
    @State private var pulseExpanded = false
    @State private var hoveredButton: AlertActionButtonKind?

    private var isCalibration: Bool {
        if case .calibration = payload.content { return true }
        return false
    }

    private var symbolName: String {
        switch payload.content {
        case .posture(let issues, _):
            return (issues.first ?? .leaningForward).symbolName
        case .wellness(let reminder, _):
            return reminder.kind.symbolName
        case .calibration(let phase):
            switch phase {
            case .countdown, .capturing, .idle: return "scope"
            case .succeeded: return "checkmark.circle.fill"
            case .failed: return "exclamationmark.triangle.fill"
            }
        }
    }

    private var titleText: String {
        let rawTitle: String
        switch payload.content {
        case .posture(let issues, _):
            rawTitle = (issues.first ?? .leaningForward).alertTitle
        case .wellness(let reminder, _):
            switch reminder.kind {
            case .sedentary:
                rawTitle = "\(reminder.kind.alertTitle)（\(reminder.elapsedWorkMinutes)分）"
            case .eyeBreak:
                rawTitle = reminder.kind.alertTitle
            }
        case .calibration(let phase):
            switch phase {
            case .countdown: return "良い姿勢でキープしてください"
            case .capturing: return "良い姿勢を登録中..."
            case .succeeded: return "良い姿勢を再登録しました"
            case .failed: return "再登録できませんでした"
            case .idle: return ""
            }
        }
        return payload.isTestPreview ? "テスト表示: \(rawTitle)" : rawTitle
    }

    private var hintText: String {
        switch payload.content {
        case .posture(let issues, _):
            return (issues.first ?? .leaningForward).hint
        case .wellness(let reminder, _):
            return reminder.kind.hint
        case .calibration(let phase):
            switch phase {
            case .countdown: return "画面の角度・座り方を整えて正面を見てください"
            case .capturing: return "そのまま少しお待ちください"
            case .succeeded: return "新しい基準で監視を再開します"
            case .failed(let message): return message
            case .idle: return ""
            }
        }
    }

    private var secondarySummary: String? {
        guard case .posture(let issues, _) = payload.content else { return nil }
        let extras = issues.dropFirst().map(\.label)
        return extras.isEmpty ? nil : "ほか: \(extras.joined(separator: "・"))"
    }

    private var badgeText: String {
        if payload.isTestPreview {
            return "プレビュー"
        }
        switch payload.content {
        case .posture(_, let elapsed):
            return "\(Int(elapsed.rounded()))秒継続"
        case .wellness(let reminder, let remaining):
            switch reminder.kind {
            case .sedentary:
                return "立ち上がろう"
            case .eyeBreak:
                return "あと \(max(1, Int(ceil(remaining))))秒"
            }
        case .calibration(let phase):
            switch phase {
            case .countdown(let remaining): return "あと \(remaining)秒"
            case .capturing(let collected, let target): return "\(collected)/\(target)"
            case .succeeded: return "完了"
            case .failed: return "エラー"
            case .idle: return ""
            }
        }
    }

    private var metrics: AlertSizeMetrics {
        AlertSizeMetrics(preset: payload.options.size)
    }

    private var isVivid: Bool {
        !isCalibration && (payload.options.style == .vivid || payload.options.style == .screenGlow)
    }

    private var colorPreset: AlertColorPreset {
        payload.options.color
    }

    private var accentColor: Color {
        if case .calibration(let phase) = payload.content {
            switch phase {
            case .succeeded: return .green
            case .failed: return .orange
            case .countdown, .capturing, .idle: return .accentColor
            }
        }
        return colorPreset.accentColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: max(8, metrics.spacing * 0.72)) {
            HStack(spacing: metrics.spacing) {
                ZStack {
                    Circle()
                        .fill(isVivid ? colorPreset.vividBadgeBackground : accentColor.opacity(0.20))
                        .frame(width: metrics.iconCircle, height: metrics.iconCircle)
                    Image(systemName: symbolName)
                        .font(.system(size: metrics.iconFont, weight: .bold))
                        .foregroundStyle(isVivid ? colorPreset.vividForegroundColor : accentColor)
                }

                VStack(alignment: .leading, spacing: payload.options.size == .extraLarge ? 4 : 2) {
                    HStack(spacing: 6) {
                        Text(titleText)
                            .font(.system(size: metrics.titleFont, weight: .bold))
                            .foregroundStyle(isVivid ? colorPreset.vividForegroundColor : Color.primary)
                            .lineLimit(1)

                        if let secondarySummary {
                            Text(secondarySummary)
                                .font(.system(size: metrics.secondaryFont, weight: .medium))
                                .foregroundStyle(isVivid ? colorPreset.vividSecondaryForegroundColor : Color.secondary)
                                .lineLimit(1)
                        }
                    }
                    Text(hintText)
                        .font(.system(size: metrics.hintFont, weight: isVivid ? .medium : .regular))
                        .foregroundStyle(isVivid ? colorPreset.vividSecondaryForegroundColor : Color.secondary)
                }

                Spacer(minLength: 8)

                Text(badgeText)
                    .font(.system(size: metrics.badgeFont, weight: .bold).monospacedDigit())
                    .foregroundStyle(isVivid ? colorPreset.vividForegroundColor : accentColor)
                    .padding(.horizontal, metrics.badgePadH)
                    .padding(.vertical, metrics.badgePadV)
                    .background(
                        Capsule()
                            .fill(isVivid ? colorPreset.vividBadgeBackground : accentColor.opacity(0.14))
                    )
            }

            actionRow
        }
        .padding(.horizontal, metrics.padH)
        .padding(.vertical, metrics.padV)
        .frame(width: metrics.width, alignment: .leading)
        .background(cardBackground)
        .overlay(cardBorder)
        .shadow(
            color: isVivid ? accentColor.opacity(pulseExpanded ? 0.55 : 0.30) : Color.black.opacity(0.22),
            radius: isVivid ? (pulseExpanded ? 26 : 16) : 18,
            x: 0,
            y: isVivid ? 10 : 8
        )
        .scaleEffect(isVivid && pulseExpanded ? 1.022 : 1.0)
        .padding(metrics.outerPadding)
        .onAppear {
            updatePulseAnimation()
        }
        .onChange(of: payload.options.style) { _, _ in
            updatePulseAnimation()
        }
        .onChange(of: isCalibration) { _, _ in
            updatePulseAnimation()
        }
    }

    @ViewBuilder
    private var actionRow: some View {
        switch payload.content {
        case .calibration(let phase):
            switch phase {
            case .countdown, .capturing:
                HStack(spacing: 8) {
                    Spacer()
                    actionButton(
                        kind: .cancelCalibration,
                        title: "中止",
                        systemImage: "xmark",
                        action: onCancelCalibration
                    )
                }
            case .failed:
                HStack(spacing: 8) {
                    Spacer()
                    actionButton(
                        kind: .cancelCalibration,
                        title: "閉じる",
                        systemImage: "xmark",
                        action: onCancelCalibration
                    )
                }
            case .succeeded, .idle:
                EmptyView()
            }
        case .posture:
            let usesSingleRow = (payload.options.size == .large || payload.options.size == .extraLarge)
            if usesSingleRow {
                HStack(spacing: 8) {
                    toleranceControl
                    Spacer()
                    mainActionButtons
                }
            } else {
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        toleranceControl
                        Spacer()
                    }
                    HStack(spacing: 6) {
                        Spacer()
                        mainActionButtons
                    }
                }
            }
        case .wellness:
            HStack(spacing: 6) {
                Spacer()
                mainActionButtons
            }
        }
    }

    private var mainActionButtons: some View {
        HStack(spacing: 6) {
            actionButton(
                kind: .recalibrate,
                title: "姿勢を再登録",
                systemImage: "scope",
                action: onRecalibrate
            )
            actionButton(
                kind: .timedPause,
                title: "\(payload.options.quickPauseMinutes)分停止",
                systemImage: "clock",
                action: onTimedPause
            )
            actionButton(
                kind: .indefinitePause,
                title: "一時停止",
                systemImage: "pause.fill",
                action: onIndefinitePause
            )
        }
    }

    private var toleranceControl: some View {
        let labelColor: Color = isVivid ? colorPreset.vividSecondaryForegroundColor : Color.secondary
        let minPct = Int((PostureSettings.minToleranceMultiplier * 100).rounded())
        let maxPct = Int((PostureSettings.maxToleranceMultiplier * 100).rounded())
        let atMin = payload.options.tolerancePercent <= minPct
        let atMax = payload.options.tolerancePercent >= maxPct
        let fontSize: CGFloat = max(10, metrics.badgeFont - 0.5)

        return HStack(spacing: 6) {
            Text("許容幅 \(payload.options.tolerancePercent)%")
                .font(.system(size: fontSize, weight: .semibold).monospacedDigit())
                .foregroundStyle(labelColor)
                .fixedSize(horizontal: true, vertical: false)

            actionButton(
                kind: .tightenTolerance,
                title: "厳しく",
                systemImage: "minus",
                isDisabled: atMin,
                action: onTightenTolerance
            )
            actionButton(
                kind: .loosenTolerance,
                title: "緩く",
                systemImage: "plus",
                isDisabled: atMax,
                action: onLoosenTolerance
            )
        }
    }

    private func actionButton(
        kind: AlertActionButtonKind,
        title: String,
        systemImage: String,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = !isDisabled && (hoveredButton == kind)
        let foreground: Color = isVivid ? colorPreset.vividForegroundColor : Color.primary
        let baseBackground: Color = isVivid ? colorPreset.vividBadgeBackground : Color.primary.opacity(0.08)
        let hoverBackground: Color = isVivid
            ? colorPreset.vividForegroundColor.opacity(colorPreset == .yellow ? 0.20 : 0.32)
            : Color.primary.opacity(0.16)
        let borderColor: Color = isVivid ? colorPreset.vividBorderColor.opacity(0.75) : Color.primary.opacity(0.16)
        let fontSize: CGFloat = max(11, metrics.badgeFont)

        return Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: fontSize, weight: .semibold).monospacedDigit())
                .foregroundStyle(foreground)
                .padding(.horizontal, metrics.badgePadH + 2)
                .padding(.vertical, metrics.badgePadV + 1)
                .fixedSize(horizontal: true, vertical: false)
                .background(
                    Capsule()
                        .fill(isHovered ? hoverBackground : baseBackground)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(borderColor, lineWidth: 1)
                )
                .contentShape(Capsule())
                .opacity(isDisabled ? 0.42 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { inside in
            hoveredButton = inside ? kind : (hoveredButton == kind ? nil : hoveredButton)
        }
    }

    @ViewBuilder
    private var cardBackground: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)
        if isVivid {
            shape.fill(
                LinearGradient(
                    colors: colorPreset.vividGradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        } else {
            shape.fill(.ultraThinMaterial)
        }
    }

    @ViewBuilder
    private var cardBorder: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)
        if isVivid {
            shape.strokeBorder(colorPreset.vividBorderColor, lineWidth: 2.2)
        } else {
            shape.strokeBorder(accentColor.opacity(0.55), lineWidth: 1.4)
        }
    }

    private func updatePulseAnimation() {
        if isVivid {
            pulseExpanded = false
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                pulseExpanded = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.15)) {
                pulseExpanded = false
            }
        }
    }
}

private struct ScreenEdgeGlowView: View {
    let color: AlertColorPreset
    @State private var glowBright = false

    private var edgeColor: Color {
        color.accentColor
    }

    var body: some View {
        let band: CGFloat = 52
        let opacity = glowBright ? 0.88 : 0.48

        ZStack {
            // Top vignette
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [edgeColor.opacity(0.65 * opacity), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: band)
                Spacer()
            }
            // Bottom vignette
            VStack(spacing: 0) {
                Spacer()
                LinearGradient(
                    colors: [.clear, edgeColor.opacity(0.65 * opacity)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: band)
            }
            // Left vignette
            HStack(spacing: 0) {
                LinearGradient(
                    colors: [edgeColor.opacity(0.60 * opacity), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: band)
                Spacer()
            }
            // Right vignette
            HStack(spacing: 0) {
                Spacer()
                LinearGradient(
                    colors: [.clear, edgeColor.opacity(0.60 * opacity)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: band)
            }
            // Outer crisp frame border
            Rectangle()
                .strokeBorder(edgeColor.opacity(opacity), lineWidth: 10)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                glowBright = true
            }
        }
    }
}

/// フォーカスを奪わずクリック操作できるフローティングHUDとクリック透過の縁グローを表示するコントローラ
@MainActor
public final class FloatingAlertWindowController {
    public var onLoosenTolerance: (() -> Void)?
    public var onTightenTolerance: (() -> Void)?
    public var onRecalibrate: (() -> Void)?
    public var onTimedPause: (() -> Void)?
    public var onIndefinitePause: (() -> Void)?
    public var onCancelCalibration: (() -> Void)?

    private var panel: NonActivatingPanel?
    private var hostingView: FirstMouseHostingView<FloatingAlertView>?
    private var edgeGlowPanel: NonActivatingPanel?
    private var edgeGlowHostingView: NSHostingView<ScreenEdgeGlowView>?

    private var isVisible = false
    private var isEdgeGlowVisible = false
    private var hideGeneration = 0

    public init() {}

    public func show(
        issues: [PostureIssueKind],
        elapsed: TimeInterval,
        options: AlertPresentationOptions = AlertPresentationOptions(),
        isTestPreview: Bool = false
    ) {
        show(
            content: .posture(
                issues: issues.isEmpty ? [.leaningForward] : issues,
                elapsed: elapsed
            ),
            options: options,
            isTestPreview: isTestPreview
        )
    }

    public func show(
        content: AlertBannerContent,
        options: AlertPresentationOptions = AlertPresentationOptions(),
        isTestPreview: Bool = false
    ) {
        let payload = FloatingAlertPayload(
            content: content,
            options: options,
            isTestPreview: isTestPreview
        )
        hideGeneration += 1

        let view = FloatingAlertView(
            payload: payload,
            onLoosenTolerance: { [weak self] in self?.onLoosenTolerance?() },
            onTightenTolerance: { [weak self] in self?.onTightenTolerance?() },
            onRecalibrate: { [weak self] in self?.onRecalibrate?() },
            onTimedPause: { [weak self] in self?.onTimedPause?() },
            onIndefinitePause: { [weak self] in self?.onIndefinitePause?() },
            onCancelCalibration: { [weak self] in self?.onCancelCalibration?() }
        )
        if let hostingView {
            hostingView.rootView = view
        } else {
            let newHosting = FirstMouseHostingView(rootView: view)
            hostingView = newHosting
        }

        let panel = ensurePanel()
        position(panel: panel, options: options)

        let isCalibrationContent: Bool
        if case .calibration = content {
            isCalibrationContent = true
        } else {
            isCalibrationContent = false
        }

        if !isCalibrationContent && options.style == .screenGlow {
            showEdgeGlow(color: options.color)
        } else {
            hideEdgeGlowImmediately()
        }

        if !isVisible {
            isVisible = true
            panel.alphaValue = 0.0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1.0
            }
        } else {
            panel.alphaValue = 1.0
            panel.orderFrontRegardless()
        }
    }

    public func hide() {
        guard isVisible || isEdgeGlowVisible else { return }
        isVisible = false
        isEdgeGlowVisible = false
        hideGeneration += 1
        let expectedGeneration = hideGeneration

        let hudPanel = panel
        let glowPanel = edgeGlowPanel

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.20
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            hudPanel?.animator().alphaValue = 0.0
            glowPanel?.animator().alphaValue = 0.0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.hideGeneration == expectedGeneration else { return }
                if !self.isVisible {
                    hudPanel?.orderOut(nil)
                }
                if !self.isEdgeGlowVisible {
                    glowPanel?.orderOut(nil)
                }
            }
        }
    }

    private func showEdgeGlow(color: AlertColorPreset) {
        let glowView = ScreenEdgeGlowView(color: color)
        if let edgeGlowHostingView {
            edgeGlowHostingView.rootView = glowView
        } else {
            edgeGlowHostingView = NSHostingView(rootView: glowView)
        }

        let glowPanel = ensureEdgeGlowPanel()
        if let screenFrame = activeScreen?.frame {
            glowPanel.setFrame(screenFrame, display: true)
        }

        if !isEdgeGlowVisible {
            isEdgeGlowVisible = true
            glowPanel.alphaValue = 0.0
            glowPanel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                glowPanel.animator().alphaValue = 1.0
            }
        } else {
            glowPanel.alphaValue = 1.0
            glowPanel.orderFrontRegardless()
        }
    }

    private func hideEdgeGlowImmediately() {
        guard isEdgeGlowVisible || edgeGlowPanel?.isVisible == true else { return }
        isEdgeGlowVisible = false
        edgeGlowPanel?.alphaValue = 0.0
        edgeGlowPanel?.orderOut(nil)
    }

    private var activeScreen: NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }

    private func makeOverlayPanel(contentRect: NSRect, ignoresMouseEvents: Bool) -> NonActivatingPanel {
        let panel = NonActivatingPanel(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = ignoresMouseEvents
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        return panel
    }

    private func ensurePanel() -> NonActivatingPanel {
        if let panel {
            return panel
        }
        let panel = makeOverlayPanel(
            contentRect: NSRect(x: 0, y: 0, width: 474, height: 126),
            ignoresMouseEvents: false
        )
        panel.contentView = hostingView
        self.panel = panel
        return panel
    }

    private func ensureEdgeGlowPanel() -> NonActivatingPanel {
        if let edgeGlowPanel {
            return edgeGlowPanel
        }
        let frame = activeScreen?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let glowPanel = makeOverlayPanel(contentRect: frame, ignoresMouseEvents: true)
        glowPanel.contentView = edgeGlowHostingView
        self.edgeGlowPanel = glowPanel
        return glowPanel
    }

    private func position(panel: NSPanel, options: AlertPresentationOptions) {
        guard let visibleFrame = activeScreen?.visibleFrame else { return }
        hostingView?.layoutSubtreeIfNeeded()
        let fitting = hostingView?.fittingSize ?? .zero
        let fallbackWidth = AlertSizeMetrics(preset: options.size).width + AlertSizeMetrics(preset: options.size).outerPadding * 2
        let size = NSSize(
            width: max(fallbackWidth, fitting.width),
            height: max(108, fitting.height)
        )

        let originX: CGFloat
        let originY: CGFloat

        switch options.position {
        case .topCenter:
            originX = visibleFrame.midX - size.width * 0.5
            originY = visibleFrame.maxY - size.height - 12
        case .topRight:
            originX = visibleFrame.maxX - size.width - 16
            originY = visibleFrame.maxY - size.height - 12
        case .center:
            originX = visibleFrame.midX - size.width * 0.5
            originY = visibleFrame.midY - size.height * 0.5
        case .bottomCenter:
            originX = visibleFrame.midX - size.width * 0.5
            originY = visibleFrame.minY + 18
        }

        panel.setFrame(NSRect(origin: NSPoint(x: originX, y: originY), size: size), display: true)
    }
}
