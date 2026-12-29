import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let previewWindowController = PreviewWindowController()

    func applicationWillFinishLaunching(_ notification: Notification) {
        applyActivationPolicy(showInDock: PostureAppModel.shared.settings.showInDock, preserveWindowFocus: false)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = PostureAppModel.shared
        model.onOpenPreviewWindow = { [weak self] in
            self?.previewWindowController.showAndFocus()
        }
        model.onShowInDockChanged = { [weak self] show in
            self?.applyActivationPolicy(showInDock: show, preserveWindowFocus: true)
        }
        applyActivationPolicy(showInDock: model.settings.showInDock, preserveWindowFocus: false)
        model.startLifecycleIfNeeded()
        previewWindowController.showAndFocus()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        previewWindowController.showAndFocus()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func applyActivationPolicy(showInDock: Bool, preserveWindowFocus: Bool) {
        let targetPolicy: NSApplication.ActivationPolicy = showInDock ? .regular : .accessory
        if NSApp.activationPolicy() != targetPolicy {
            NSApp.setActivationPolicy(targetPolicy)
        }
        if preserveWindowFocus, PostureAppModel.shared.isPreviewWindowVisible {
            DispatchQueue.main.async { [weak self] in
                guard let self, PostureAppModel.shared.isPreviewWindowVisible else { return }
                self.previewWindowController.bringToFrontIfVisible()
            }
        }
    }
}

private struct MenuBarIconLabel: View {
    @ObservedObject var icon: MenuBarIconModel

    var body: some View {
        Image(systemName: icon.symbolName)
            .accessibilityLabel(icon.accessibilityLabel)
    }
}

@main
struct PostureGuardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(model: PostureAppModel.shared)
        } label: {
            MenuBarIconLabel(icon: PostureAppModel.shared.menuBarIcon)
        }
        .menuBarExtraStyle(.window)
    }
}
