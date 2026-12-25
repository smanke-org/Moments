import AppKit

/// Quits Moments without asking: for quitting itself (installing an update).
@MainActor
enum QuitConfirmation {
    private(set) static var confirmed = false

    static func quitNow() {
        confirmed = true
        NSApp.terminate(nil)
    }
}

/// Owns the long-lived objects and starts them at launch.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let launchAtLogin = LaunchAtLogin()
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if DemoMoments.isOn {
            DemoMoments.open()
            NSApp.mainMenu = makeMainMenu()
            NSApp.appearance = NSAppearance(named: CommandLine.arguments.contains("-demoLight") ? .aqua : .darkAqua)
            // Drawn as the active window without taking the keyboard from anyone.
            let yes = imp_implementationWithBlock({ _ in true } as @convention(block) (AnyObject) -> Bool)
            for name in ["isKeyWindow", "isMainWindow", "_hasActiveAppearance", "_hasKeyAppearance", "_hasMainAppearance"] {
                if let method = class_getInstanceMethod(NSWindow.self, Selector(name)) { method_setImplementation(method, yes) }
            }
            MainWindow.shared.show()
            // Screenshots are taken on a Retina display when there is one.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                guard let window = MainWindow.shared.window, let screen = NSScreen.screens.first(where: { $0.backingScaleFactor > 1 }) else { return }
                window.setFrame(NSRect(x: screen.visibleFrame.minX + 40, y: screen.visibleFrame.maxY - 800, width: 1120, height: 760), display: true)
            }
            return
        }
        #endif
        SettingsWindow.shared.launchAtLogin = launchAtLogin
        // Before anything saves a setting: none saved means a brand-new install.
        let newInstall = (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]).isEmpty
        Diagnostics.note("launch \(AppInfo.displayVersion) from \(Bundle.main.bundlePath)")
        // macOS can hand back a blank icon, seen where the iPhone build with the same bundle ID exists too.
        NSApp.applicationIconImage = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        AppAppearance.start()
        NSApp.mainMenu = makeMainMenu()
        statusItem = StatusItemController()
        AppPresence.followWindows()
        AppPresence.applyDock()
        // CloudKit announces changes made on the iPhone by silent push.
        NSApp.registerForRemoteNotifications()
        SyncWatcher.shared.start()
        AgentSocket.listen { await AgentRouter.handle($0) }
        listenForDebugCommands()

        // An automatic update must not restart Moments in the middle of something.
        AutoUpdater.shared.appBusyReason = {
            if SyncWatcher.shared.isRecording { return "a voice note is recording" }
            if NSApp.modalWindow != nil || NSApp.windows.contains(where: { $0.attachedSheet != nil }) { return "a Moments dialog is open" }
            return nil
        }
        SettingsSync.shared.onApply = {
            AppSettings.shared.reload()
            MenuHub.shared.reload()
            NotificationCenter.default.post(name: AppPresence.menuBarDidChange, object: nil)
            AppPresence.applyDock()
            AutoUpdater.shared.reloadPolicy()
        }
        SettingsSync.shared.launch(newInstall: newInstall)
        AutoUpdater.shared.start(newInstall: newInstall)

        // Opened at login: keep up to date without a window.
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin { MainWindow.shared.show() }
    }

    // MARK: Menus

    /// About, Check for Updates…, Our other apps…, Settings…, Hide and Quit; Edit for the
    /// Settings fields; Window; Help with ⌘? and the website.
    private func makeMainMenu() -> NSMenu {
        let mainMenu = AppPresence.mainMenu(appName: "Moments", settingsTitle: "Settings…",
                                            target: self, settings: #selector(showSettings))
        // Right below About in the app menu.
        let appMenu = mainMenu.items.first?.submenu
        #if APPSTORE
        let otherAppsIndex = 1
        #else
        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        appMenu?.insertItem(updates, at: 1)
        let otherAppsIndex = 2
        #endif
        let otherApps = NSMenuItem(title: "Our other apps…", action: #selector(showOtherApps), keyEquivalent: "")
        otherApps.target = self
        appMenu?.insertItem(otherApps, at: otherAppsIndex)

        // Edit, so ⌘C, ⌘V and ⌘A work in text fields.
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Delete", action: Selector(("delete:")), keyEquivalent: "")
        editItem.submenu = edit
        mainMenu.insertItem(editItem, at: 1)

        let viewItem = NSMenuItem()
        let view = NSMenu(title: "View")
        let refresh = NSMenuItem(title: "Refresh", action: #selector(refreshMoments), keyEquivalent: "r")
        refresh.target = self
        view.addItem(refresh)
        view.addItem(.separator())
        view.addItem(withTitle: "Toggle Sidebar", action: #selector(NSSplitViewController.toggleSidebar(_:)), keyEquivalent: "s")
            .keyEquivalentModifierMask = [.command, .control]
        viewItem.submenu = view
        mainMenu.insertItem(viewItem, at: 2)

        // The window back, from the Window menu.
        if let windowMenu = NSApp.windowsMenu {
            windowMenu.addItem(.separator())
            let open = NSMenuItem(title: "Moments", action: #selector(showMainWindow), keyEquivalent: "0")
            open.target = self
            windowMenu.addItem(open)
        }

        // Help menu, with the standard ⌘? (macOS adds its search field).
        let helpItem = NSMenuItem()
        let help = NSMenu(title: "Help")
        let helpOpen = NSMenuItem(title: "Moments Help", action: #selector(showHelp), keyEquivalent: "?")
        helpOpen.target = self
        help.addItem(helpOpen)
        helpItem.submenu = help
        mainMenu.addItem(helpItem)
        NSApp.helpMenu = help
        return mainMenu
    }

    // MARK: App events

    /// Quitting asks first while "Ask before quitting" is on — not when macOS is logging out,
    /// restarting or shutting down, and not when Moments quits itself to install an update.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let systemQuit = NSAppleEventManager.shared().currentAppleEvent?
            .attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil
        guard AppSettings.shared.confirmQuit, !QuitConfirmation.confirmed, !systemQuit else { return .terminateNow }

        // Without a Dock icon the app must be a regular one for the alert to come to the front;
        // the old policy goes back a runloop turn later, once the alert is gone.
        let previousPolicy = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        defer { DispatchQueue.main.async { NSApp.setActivationPolicy(previousPolicy) } }

        let alert = NSAlert()
        alert.messageText = "Quit Moments?"
        alert.informativeText = "Closing the window instead keeps Moments up to date in the background."
        // Quit has no key, so Return does nothing: quitting takes a click, never a stray keystroke.
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit").keyEquivalent = ""
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't ask again"
        alert.layout()
        NSApp.activate(ignoringOtherApps: true)
        alert.window.makeKeyAndOrderFront(nil)

        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        if alert.suppressionButton?.state == .on { AppSettings.shared.confirmQuit = false }
        return .terminateNow
    }

    /// Closing the window keeps Moments running, so it stays up to date.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// The Dock icon's right-click menu, when "Show in Dock" is on.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        AppPresence.dockMenu(title: "Settings…", target: self, action: #selector(showSettings))
    }

    /// Clicking the Dock icon, or opening the app again from Applications or Spotlight,
    /// brings the window back — the way back when both icons are hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainWindow.shared.show() }
        return true
    }

    @objc func refreshMoments() { MainWindow.shared.refresh() }
    @objc func showSettings() { SettingsWindow.shared.show() }
    @objc func showMainWindow() { MainWindow.shared.show() }
    @objc func showHelp() { HelpWindow.shared.show() }
    @objc func checkForUpdates() { UpdateController.checkForUpdates() }

    /// The app menu's About item (`AppPresence.mainMenu`).
    @objc func showAbout() { AppInfo.showAbout() }

    /// The developer's site, which lists every app.
    @objc func showOtherApps() { AppLinks.openOtherApps() }

    // MARK: Debugging

    /// Development affordance, only with MOMENTS_DEBUG=1. A distributed notification
    /// `com.maclive.Moments.debug` whose object is a command runs it in the running app;
    /// results go to ~/Library/Logs/Moments.log. Commands: `show:settings|help|about|main|<tab>`,
    /// `help:<topic>`, `sync:on|off|state`, `look:<appearance>`.
    private func listenForDebugCommands() {
        guard Diagnostics.isEnabled else { return }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.maclive.Moments.debug"), object: nil, queue: .main
        ) { note in
            let command = note.object as? String ?? ""
            MainActor.assumeIsolated { [weak self] in self?.runDebugCommand(command) }
        }
        Diagnostics.note("debug commands on")
    }

    private func runDebugCommand(_ command: String) {
        let parts = command.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return Diagnostics.note("debug: bad command \(command)") }
        switch (parts[0], parts[1]) {
        case ("show", "settings"): SettingsWindow.shared.show()
        case ("show", "help"): HelpWindow.shared.show()
        case ("show", "about"): AppInfo.showAbout()
        case ("show", "main"): MainWindow.shared.show()
        case ("help", let topic): HelpWindow.shared.show(topic: topic)
        case ("show", let tab): SettingsWindow.shared.show(tab: tab)
        case ("look", let look):
            UserDefaults.standard.set(look, forKey: AppAppearance.key)
        case ("sync", "state"):
            Diagnostics.note("sync on=\(SettingsSync.shared.isEnabled) appearance=\(AppAppearance.current.rawValue) status=\(SettingsSync.shared.status ?? "-") problem=\(SettingsSync.shared.problem ?? "-")")
        case ("sync", "on"): SettingsSync.shared.isEnabled = true
        case ("sync", "off"): SettingsSync.shared.isEnabled = false
        default: Diagnostics.note("debug: unknown command \(command)")
        }
    }
}
