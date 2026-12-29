import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let previewWindowController = PreviewWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = PostureAppModel.shared
        model.onOpenPreviewWindow = { [weak self] in
            self?.previewWindowController.showAndFocus()
        }
        model.startLifecycleIfNeeded()
        previewWindowController.showAndFocus()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        previewWindowController.showAndFocus()
        return true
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
