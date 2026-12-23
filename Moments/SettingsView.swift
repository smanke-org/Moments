import CloudKit
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(journalShortcutKey) private var journalShortcut = defaultJournalShortcut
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
                    LabeledContent("Shortcut") {
                        TextField(defaultJournalShortcut, text: $journalShortcut).multilineTextAlignment(.trailing)
                    }
                } header: { Text("Add to Journal") } footer: {
                    Text("The name of your shortcut that makes Journal entries. The Add to Journal button runs it with the moment you're viewing, or a whole day from the list.")
                }
                NamedPlacesSection()
                BackupSection()
                Section {
                    LabeledContent("iCloud", value: cloud)
                } header: { Text("Sync") } footer: {
                    Text("Your moments sync privately through your own iCloud between your devices.")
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
