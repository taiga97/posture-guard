import AppKit
import SwiftUI

/// 起動時や再オープン時、メニューバーから開くプレビュー・設定ウィンドウを管理するコントローラ
@MainActor
public final class PreviewWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var hasPositionedOnce = false

    public override init() {
        super.init()
    }

    public func showAndFocus() {
        let window = ensureWindow()
        PostureAppModel.shared.setPreviewWindowVisible(true)
        if !hasPositionedOnce {
            window.center()
            hasPositionedOnce = true
        }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    public func bringToFrontIfVisible() {
        guard let window, window.isVisible else { return }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    public func windowWillClose(_ notification: Notification) {
        PostureAppModel.shared.setPreviewWindowVisible(false)
    }

    private func ensureWindow() -> NSWindow {
        if let window {
            return window
        }

        let contentView = CalibrationPreviewWindow(model: PostureAppModel.shared)
        let hostingController = NSHostingController(rootView: contentView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 830, height: 530),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "猫背レーダー — プレビュー & 設定"
        window.minSize = NSSize(width: 790, height: 500)
        window.isReleasedWhenClosed = false
        window.contentViewController = hostingController
        window.delegate = self
        self.window = window
        return window
    }
}
