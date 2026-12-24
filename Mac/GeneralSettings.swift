import SwiftUI

/// Settings › General: the app's look, where it shows itself, quitting, sync and updates.
struct GeneralSettings: View {
    @Bindable var settings = AppSettings.shared
    @Bindable var hub = MenuHub.shared
    let launchAtLogin: LaunchAtLogin
    @State private var cloud = "Checking…"

    var body: some View {
        Form {
            AppearanceSection(appName: "Moments")
            Section {
                Toggle("Open Moments at login", isOn: Binding(get: { launchAtLogin.isEnabled }, set: { launchAtLogin.set($0) }))
                    .disabled(!LaunchAtLogin.isInstalled && !launchAtLogin.isEnabled)
                if launchAtLogin.needsApproval {
                    HStack {
                        Caption("Waiting for your approval in Login Items.")
                        Button("Open Login Items") { launchAtLogin.openLoginItemsSettings() }.controlSize(.small)
                    }
                }
                Toggle("Ask before quitting", isOn: $settings.confirmQuit)
            }
            Section {
                Toggle("Show in Dock", isOn: $settings.showInDock)
                    .help("A Dock icon whose right-click menu opens Settings.")
                Toggle("Show in menu bar", isOn: $settings.showInMenuBar)
                    .help("A menu bar icon with Open Moments, Refresh, Settings and updates.")
                Toggle("Put in ToolHUD’s menu while ToolHUD is running", isOn: $hub.foldIntoToolHUD)
                    .help("ToolHUD shows this menu as a submenu of its own, and the Moments icon leaves the menu bar until ToolHUD quits.")
                if !settings.showInDock {
                    Caption("The Dock icon still shows while a Moments window is open, because macOS only gives an app its menus at the top of the screen along with a Dock icon.")
                }
                if !settings.showInDock && !settings.showInMenuBar {
                    Caption(AppPresence.hiddenEverywhereNote(appName: "Moments", settingsName: "its window"))
                }
            }
            Section {
                LabeledContent("iCloud", value: cloud)
                LabeledContent(SyncWatcher.shared.lastRefreshed.map { "Refreshed at \($0.formatted(date: .omitted, time: .shortened))" } ?? "Check for changes now") {
                    Button(SyncWatcher.shared.isRefreshing ? "Refreshing…" : "Refresh") { MainWindow.shared.refresh() }
                        .disabled(SyncWatcher.shared.isRefreshing)
                }
            } header: { Text("Moments Sync") } footer: {
                Caption("Moments you capture on your other devices sync here privately through your own iCloud.")
            }
            SyncUpdateSections()
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin.refresh() }
        .task { cloud = await CloudStatus.text() }
    }
}
