import CloudKit
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(journalShortcutKey) private var journalShortcut = defaultJournalShortcut
    @AppStorage(journalUsesShortcutKey) private var usesShortcut = false
    #if os(iOS)
    @State private var arrivals = ArrivalMonitor.shared
    #endif
    @State private var cloud = "Checking…"
    @State private var confirmForget = false

    var body: some View {
        NavigationStack {
            Form {
                #if os(iOS)
                Section {
                    Picker("Suggest a Moment", selection: $arrivals.mode) {
                        ForEach(ArrivalMode.allCases) { Text($0.title).tag($0) }
                    }
                    if arrivals.mode != .off {
                        if arrivals.locationStatus != .authorizedAlways {
                            warning("Set Location to Always so Moments can notice arrivals while it's closed.")
                        }
                        if arrivals.notificationsDenied { warning("Turn on notifications so Moments can ask you.") }
                        Button("Forget Visited Places") { confirmForget = true }
                    }
                } header: { Text("When I Arrive") } footer: {
                    Text("Moments asks a few minutes after you stop somewhere. Nothing is saved unless you choose Save. New Places skips anywhere you've already been; that list stays on this \(UIDevice.current.model).")
                }
                #endif
                Section {
                    Toggle("Use a Shortcut", isOn: $usesShortcut)
                    if usesShortcut {
                        LabeledContent("Name") {
                            TextField(defaultJournalShortcut, text: $journalShortcut).multilineTextAlignment(.trailing)
                        }
                        NavigationLink("How to Make It") { ShortcutGuide(name: journalShortcut) }
                    }
                } header: { Text("Add to Journal") } footer: {
                    Text("Add to Journal opens the share sheet, where you choose Journal. A shortcut you make once can do it in one tap and keep the moment's original date.")
                }
                NamedPlacesSection()
                BackupSection()
                Section {
                    LabeledContent("iCloud", value: cloud)
                } header: { Text("Sync") } footer: {
                    Text("Your moments sync privately through your own iCloud between your devices.")
                }
                Section("About") {
                    NavigationLink("Privacy Policy") { PrivacyPolicyView() }
                    Link("\(WeatherCredit.mark) Data Sources", destination: WeatherCredit.url)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            #if os(iOS)
            .confirmationDialog("Forget Visited Places?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Forget Places", role: .destructive) { arrivals.forgetPlaces() }
            } message: { Text("Your moments are kept. Places without a moment will count as new again.") }
            #endif
            .task { cloud = await CloudStatus.text() }
            #if os(iOS)
            .onChange(of: scenePhase) { Task { await arrivals.refreshNotificationStatus() } }
            #endif
        }
    }

    private func warning(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(text, systemImage: "exclamationmark.triangle").font(.subheadline)
            Button("Open \(UIDevice.current.model) Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }.font(.subheadline)
        }
    }
}

private struct ShortcutGuide: View {
    @Environment(\.openURL) private var openURL
    let name: String

    var body: some View {
        Form {
            Section {
                step(1, "In Shortcuts, make a new shortcut named \"\(name.isEmpty ? defaultJournalShortcut : name)\".")
                step(2, "Add **Get Latest Moment** from Moments.")
                step(3, "Add **Get Latest Moment Photo** from Moments.")
                step(4, "Add **Create Entry** from Journal.")
                step(5, "In Create Entry, set Message to the moment's Journal Text, Title to its Title, Date to its Date, and Media Items to Get Latest Moment Photo.")
            } footer: {
                Text("Shortcuts may ask for permission the first time. Entries made this way have no map.")
            }
            Button("Open Shortcuts") { openURL(URL(string: "shortcuts://create-shortcut")!) }
        }
        .navigationTitle("Journal Shortcut")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        Label { Text(text) } icon: { Image(systemName: "\(number).circle.fill") }
    }
}
