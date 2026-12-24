import SwiftUI

/// The iCloud settings sync and update choices, as sections of General's grouped Form.
struct SyncUpdateSections: View {
    @ObservedObject private var updater = AutoUpdater.shared

    var body: some View {
        SettingsSyncSection(title: "Sync settings with your other Macs", footer: SyncText.footer)

        #if APPSTORE
        Section {
            LabeledContent("Version \(AppInfo.displayVersion)") {
                Button("What's New…") { SettingsWindow.shared.showWhatsNew() }
            }
        } header: {
            Text("Version")
        } footer: {
            Caption("The App Store keeps Moments up to date.")
        }
        #else
        Section {
            Picker("When an update is available", selection: $updater.policy) {
                ForEach(UpdatePolicy.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if updater.policy != .off {
                UpdateIntervalPicker(interval: $updater.interval)
            }
            if let staged = updater.staged {
                LabeledContent("Version \(staged.version) is ready") {
                    Button("Install Now") { updater.installNow() }
                }
            }
            LabeledContent("Version \(AppInfo.displayVersion)") {
                HStack {
                    Button("What's New…") { SettingsWindow.shared.showWhatsNew() }
                    Button("Check Now") { UpdateController.checkForUpdates() }
                }
            }
            if let error = updater.lastError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            if updater.policy != .off && !updater.notificationsAllowed {
                LabeledContent {
                    Button("Open Notification Settings") { AutoUpdater.openNotificationSettings() }
                } label: {
                    Label("Notifications are off for Moments, so update news only shows in the menu.", systemImage: "bell.slash")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
        } header: {
            Text("Updates")
        } footer: {
            Caption(updateFooter)
        }
        .onAppear { updater.refreshNotificationStatus() }
        #endif
    }

    private var updateFooter: String {
        switch updater.policy {
        case .automatic:
            return "Moments checks \(updater.interval.phrase). A new version installs itself when you aren't recording a voice note or in a dialog, no app is presenting or keeping the screen awake, and your Mac hasn't been used for 2 minutes. You'll get a notification when it's done."
        case .ask:
            return "Moments checks \(updater.interval.phrase) and sends a notification when a new version is out. Nothing installs until you choose to."
        case .off:
            return "Moments won't look for updates on its own. Use Check Now whenever you like."
        }
    }
}

enum SyncText {
    #if APPSTORE
    static let footer = "Keeps the appearance, asking before quitting and where Moments appears the same on every Mac signed in to your iCloud account with this turned on. Your moments sync either way."
    #else
    static let footer = "Keeps the appearance, asking before quitting, where Moments appears and the update choices the same on every Mac signed in to your iCloud account with this turned on. Your moments sync either way."
    #endif
}
