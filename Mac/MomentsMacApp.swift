import SwiftData
import SwiftUI

@main
struct MomentsMacApp: App {
    @NSApplicationDelegateAdaptor(MacDelegate.self) private var delegate

    var body: some Scene {
        Window("Moments", id: "main") { MacMomentsView() }
            .modelContainer(Store.container)
            .defaultSize(width: 980, height: 720)
        Settings { MacSettingsView() }
    }
}

final class MacDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppAppearance.start()
        // CloudKit announces changes made on the iPhone by silent push.
        NSApp.registerForRemoteNotifications()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct MacSettingsView: View {
    @State private var cloud = "Checking…"

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                Form {
                    AppearanceSection(appName: "Moments")
                    Section {
                        LabeledContent("iCloud", value: cloud)
                    } footer: {
                        Text("Moments you capture on your iPhone sync here privately through your own iCloud.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
            }
        }
        .frame(minWidth: 460, minHeight: 280)
        .task { cloud = await CloudStatus.text() }
    }
}
