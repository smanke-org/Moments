import CoreData
import SwiftData
import SwiftUI

@main
struct MomentsMacApp: App {
    @NSApplicationDelegateAdaptor(MacDelegate.self) private var delegate

    @State private var sync = SyncWatcher.shared

    var body: some Scene {
        Window("Moments", id: "main") {
            Group {
                if let container = sync.container { MacMomentsView().modelContainer(container) } else { Color.clear }
            }
            .frame(minWidth: 640, minHeight: 420)
        }
            .defaultSize(width: 980, height: 720)
        Settings {
            if let container = sync.container { MacSettingsView().modelContainer(container) }
        }
    }
}

final class MacDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppAppearance.start()
        // CloudKit announces changes made on the iPhone by silent push.
        NSApp.registerForRemoteNotifications()
        SyncWatcher.shared.start()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-logSync") {
            setlinebuf(stdout)
            NotificationCenter.default.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main) { note in
                guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event,
                      event.endDate != nil else { return }
                print(Date.now, "event", ["setup", "import", "export"][event.type.rawValue], event.succeeded, event.error ?? "")
                let names = (try? ModelContext(Store.container).fetch(FetchDescriptor<Moment>()).map { "\($0.title), \($0.pictures.count) photos\($0.journaledAt == nil ? "" : ", sent")" }) ?? []
                print("  moments:", names)
            }
        }
        #endif
    }

    #if DEBUG
    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) { print(Date.now, "push registered") }
    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) { print(Date.now, "push failed", error) }
    func application(_ application: NSApplication, didReceiveRemoteNotification info: [String: Any]) { print(Date.now, "push received") }
    #endif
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
                        Text("Moments you capture on your other devices sync here privately through your own iCloud.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
            }
            Tab("Places", systemImage: "mappin.and.ellipse") { Form { NamedPlacesSection() }.formStyle(.grouped) }
            Tab("Backup", systemImage: "externaldrive") { Form { BackupSection() }.formStyle(.grouped) }
            Tab("Privacy", systemImage: "hand.raised") { PrivacyPolicyView() }
        }
        .frame(minWidth: 460, minHeight: 280)
        .task { cloud = await CloudStatus.text() }
    }
}
