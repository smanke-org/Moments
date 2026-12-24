import AppKit

/// The menu bar menu, when "Show in menu bar" is on. Rebuilt each time it opens, so the
/// update item is current. The menu holds actions; preferences live in Settings.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    override init() {
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        // Enabled state is set by hand below; auto-enabling would override it.
        menu.autoenablesItems = false
        statusItem.menu = menu
        statusItem.button?.image = MenuBarIcon.pin()
        // Settings can hide the icon, and ToolHUD can take the menu into its own while it runs.
        statusItem.isVisible = MenuHub.shared.showsOwnIcon
        NotificationCenter.default.addObserver(forName: AppPresence.menuBarDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.statusItem.isVisible = MenuHub.shared.showsOwnIcon }
        }
        MenuHub.shared.start(menu: { [weak self] in
            let menu = NSMenu()
            menu.autoenablesItems = false
            self?.menuNeedsUpdate(menu)
            return menu
        }, icon: { [weak self] in self?.statusItem.button?.image })
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: "Open Moments", action: #selector(openWindow), target: self).showIcon("macwindow")
        let sync = SyncWatcher.shared
        let refresh = menu.addItem(withTitle: sync.isRefreshing ? "Refreshing…" : "Refresh", action: #selector(refresh), target: self)
        refresh.showIcon("arrow.clockwise")
        refresh.isEnabled = !sync.isRefreshing
        if let date = sync.lastRefreshed {
            menu.addItem(withTitle: "Refreshed at \(date.formatted(date: .omitted, time: .shortened))", action: nil, target: nil).isEnabled = false
        }

        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",", target: self).showIcon("gearshape")
        menu.addItem(withTitle: "Moments Help", action: #selector(showHelp), target: self).showIcon("questionmark.circle")
        #if !APPSTORE
        if let staged = AutoUpdater.shared.staged {
            menu.addItem(withTitle: "Update to \(staged.version) Now", action: #selector(installStagedUpdate), target: self)
                .showIcon("arrow.down.circle")
        } else if let pending = UpdateAvailability.shared.pending {
            menu.addItem(withTitle: "Update to \(pending)…", action: #selector(checkForUpdates), target: self)
                .showIcon("arrow.down.circle").toolTip = "A newer release is available. Installing it needs your confirmation."
        } else {
            menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), target: self)
                .showIcon("arrow.down.circle")
        }
        #endif
        menu.addItem(withTitle: "About Moments", action: #selector(showAbout), target: self)
        menu.addItem(withTitle: "Our other apps…", action: #selector(showOtherApps), target: self)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Moments", action: #selector(quit), keyEquivalent: "q", target: self)
        menu.addItem(.separator())
        let version = menu.addItem(withTitle: "Moments \(AppInfo.displayVersion)", action: nil, target: nil)
        version.isEnabled = false
    }

    @objc private func openWindow() { MainWindow.shared.show() }
    @objc private func refresh() { MainWindow.shared.refresh() }
    @objc private func showSettings() { SettingsWindow.shared.show() }
    @objc private func showHelp() { HelpWindow.shared.show() }
    @objc private func checkForUpdates() { UpdateController.checkForUpdates() }
    @objc private func installStagedUpdate() { AutoUpdater.shared.installNow() }
    @objc private func showAbout() { AppInfo.showAbout() }
    @objc private func showOtherApps() { AppLinks.openOtherApps() }
    @objc private func quit() { NSApp.terminate(nil) }
}

@MainActor
extension NSMenu {
    /// An item aimed at `target`.
    @discardableResult
    func addItem(withTitle title: String, action: Selector?, keyEquivalent: String = "", target: AnyObject?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = target
        addItem(item)
        return item
    }
}

/// The developer's site, which lists every app.
enum AppLinks {
    static let otherApps = URL(string: "https://stevemanke.com/")!
    @MainActor static func openOtherApps() { NSWorkspace.shared.open(otherApps) }
}

@MainActor
enum MenuBarIcon {
    /// A template, so macOS colors it for light and dark menu bars.
    static func pin() -> NSImage {
        let image = NSImage(systemSymbolName: "mappin.and.ellipse", accessibilityDescription: "Moments") ?? NSImage()
        image.isTemplate = true
        return image
    }
}
