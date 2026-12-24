import AppKit
import SwiftUI

/// The Moments window. Closing it leaves Moments running and syncing; the Dock icon, the menu
/// bar menu or opening the app again brings it back.
@MainActor
final class MainWindow {
    static let shared = MainWindow()
    private(set) var window: NSWindow?

    func show() {
        let isNew = window == nil
        if isNew {
            let hosting = NSHostingController(rootView: MainContent())
            hosting.sizingOptions = [.minSize]
            // Puts the sidebar button, Refresh and search in this AppKit window's toolbar.
            hosting.sceneBridgingOptions = [.toolbars]
            let window = NSWindow(contentViewController: hosting)
            window.title = AppInfo.name
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.toolbarStyle = .unified
            window.setContentSize(NSSize(width: 980, height: 720))
            window.isReleasedWhenClosed = false
            window.center()
            window.setFrameAutosaveName("MomentsMain")
            self.window = window
        }
        AppPresence.willShowWindow()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        // A new window puts the cursor in the notes with all of them selected, where one stray key replaces them.
        if isNew { DispatchQueue.main.async { [window] in window?.makeFirstResponder(nil) } }
    }

    /// Refresh from a menu, where there may be no window to show a problem in.
    func refresh() {
        Task {
            await SyncWatcher.shared.refresh()
            if SyncWatcher.shared.refreshProblem != nil { show() }
        }
    }
}

private struct MainContent: View {
    var body: some View {
        Group {
            if let container = SyncWatcher.shared.container { MacMomentsView().modelContainer(container) } else { Color.clear }
        }
        .frame(minWidth: 640, minHeight: 420)
    }
}
