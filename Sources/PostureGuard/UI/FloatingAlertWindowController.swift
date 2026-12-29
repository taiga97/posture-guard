import AppKit
import SwiftUI
import PostureCore

private final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct FloatingAlertPayload: Equatable {
    let issues: [PostureIssueKind]
    let elapsedSeconds: TimeInterval
    let isTestPreview: Bool
}

private struct FloatingAlertView: View {
    let payload: FloatingAlertPayload

    private var primaryIssue: PostureIssueKind {
        payload.issues.first ?? .leaningForward
    }

    private var accentColor: Color {
        payload.isTestPreview ? Color.orange : Color(red: 0.96, green: 0.42, blue: 0.25)
    }

    private var secondarySummary: String? {
        let extras = payload.issues.dropFirst().map(\.label)
        return extras.isEmpty ? nil : "ほか: \(extras.joined(separator: "・"))"
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.20))
                    .frame(width: 38, height: 38)
                Image(systemName: primaryIssue.symbolName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(accentColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(payload.isTestPreview ? "テスト表示: \(primaryIssue.alertTitle)" : primaryIssue.alertTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)

                    if let secondarySummary {
                        Text(secondarySummary)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(primaryIssue.hint)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(payload.isTestPreview ? "プレビュー" : "\(Int(payload.elapsedSeconds.rounded()))秒継続")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(accentColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(accentColor.opacity(0.14))
                )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: 440, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(accentColor.opacity(0.45), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.22), radius: 18, x: 0, y: 8)
        .padding(12)
    }
}

/// フォーカスを奪わずクリック透過で画面上部にフローティングHUDを表示するコントローラ
@MainActor
public final class FloatingAlertWindowController {
    private var panel: NonActivatingPanel?
    private var hostingView: NSHostingView<FloatingAlertView>?
    private var isVisible = false
    private var hideGeneration = 0

    public init() {}

    public func show(issues: [PostureIssueKind], elapsed: TimeInterval, isTestPreview: Bool = false) {
        let payload = FloatingAlertPayload(
            issues: issues.isEmpty ? [.leaningForward] : issues,
            elapsedSeconds: elapsed,
            isTestPreview: isTestPreview
        )
        hideGeneration += 1

        let view = FloatingAlertView(payload: payload)
        if let hostingView {
            hostingView.rootView = view
        } else {
            let newHosting = NSHostingView(rootView: view)
            newHosting.frame = NSRect(x: 0, y: 0, width: 464, height: 92)
            hostingView = newHosting
        }

        let panel = ensurePanel()
        position(panel: panel)

        if !isVisible {
            isVisible = true
            panel.alphaValue = 0.0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1.0
            }
        }
    }

    public func hide() {
        guard isVisible, let panel else { return }
        isVisible = false
        hideGeneration += 1
        let expectedGeneration = hideGeneration

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.20
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.hideGeneration == expectedGeneration, !self.isVisible else { return }
                panel.orderOut(nil)
            }
        }
    }

    private func ensurePanel() -> NonActivatingPanel {
        if let panel {
            return panel
        }
        let panel = NonActivatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 464, height: 92),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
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
        panel.contentView = hostingView
        self.panel = panel
        return panel
    }

    private func position(panel: NSPanel) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let visibleFrame = screen?.visibleFrame else { return }
        let fittingSize = hostingView?.fittingSize ?? NSSize(width: 464, height: 92)
        let size = NSSize(width: max(464, fittingSize.width), height: max(84, fittingSize.height))
        let originX = visibleFrame.midX - size.width * 0.5
        let originY = visibleFrame.maxY - size.height - 10
        panel.setFrame(NSRect(origin: NSPoint(x: originX, y: originY), size: size), display: true)
    }
}
