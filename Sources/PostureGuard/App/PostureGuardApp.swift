import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        PostureAppModel.shared.startLifecycleIfNeeded()
    }
}

@main
struct PostureGuardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = PostureAppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(model: model)
        } label: {
            Image(systemName: model.menuBarSymbolName)
                .accessibilityLabel("Posture Guard: \(model.statusSummaryText)")
        }
        .menuBarExtraStyle(.window)

        Window("Posture Guard — プレビュー & 設定", id: "preview") {
            CalibrationPreviewWindow(model: model)
        }
        .defaultSize(width: 790, height: 500)
        .windowResizability(.contentMinSize)
    }
}
