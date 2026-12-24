import CloudKit
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Keeps settings the same on your devices through iCloud's key-value store. Off until turned
/// on. Macs share one set, and iPhone, iPad and Vision Pro another, because their settings
/// differ. The newest change wins as a whole. Anything about one device stays there: arrival
/// suggestions (they need that device's location permission) and window sizes.
@MainActor
final class SettingsSync: ObservableObject {
    static let shared = SettingsSync()

    @Published var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            // What changed while sync was off isn't a new change to send.
            last = snapshot()
            pendingWrite?.cancel()
            defaults.set(isEnabled, forKey: "settingsSync.enabled")
            // Joining takes the settings already in iCloud, if there are any.
            localModified = nil
            status = nil
            if isEnabled { start() }
        }
    }
    @Published private(set) var status: String?
    @Published private(set) var problem: String?

    /// Called after another device's settings were adopted.
    var onApply: (() -> Void)?

    /// Every synced key with its default, so a setting never touched here is still sent.
    #if os(macOS)
    static let keys: [String: Any] = {
        var keys: [String: Any] = [
            "showInDock": true, "showInMenuBar": false, MenuHub.foldKey: false,
            AppAppearance.key: AppAppearance.system.rawValue, "confirmQuit": true,
        ]
        #if !APPSTORE
        keys[UpdatePolicy.key] = UpdatePolicy.ask.rawValue
        keys[UpdateInterval.valueKey] = UpdateInterval.standard.value
        keys[UpdateInterval.unitKey] = UpdateInterval.standard.unit.rawValue
        #endif
        return keys
    }()
    private static let document = "settings.mac"
    #else
    static let keys: [String: Any] = [
        journalUsesShortcutKey: false, journalShortcutKey: defaultJournalShortcut,
        AppLook.key: AppLook.system.rawValue,
    ]
    private static let document = "settings.mobile"
    #endif

    private let cloud = NSUbiquitousKeyValueStore.default
    private let defaults = UserDefaults.standard
    private var last: NSDictionary = [:]
    private var started = false
    private var applying = false
    private var adoptsFirst = false
    private var pendingWrite: Task<Void, Never>?

    private var localModified: Date? {
        get { defaults.object(forKey: "settingsSync.localModified") as? Date }
        set { defaults.set(newValue, forKey: "settingsSync.localModified") }
    }

    private init() { isEnabled = defaults.bool(forKey: "settingsSync.enabled") }

    /// Call at launch. On a brand-new install, settings already in iCloud mean sync is on
    /// elsewhere, so it turns itself on here.
    func launch(newInstall: Bool) {
        adoptsFirst = newInstall && !isEnabled
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: cloud, queue: .main) { _ in
            MainActor.assumeIsolated { SettingsSync.shared.pull() }
        }
        cloud.synchronize()
        if isEnabled { start() } else { pull() }
    }

    func syncNow() {
        cloud.synchronize()
        pull()
        checkAccount()
    }

    private func start() {
        last = snapshot()
        if !started {
            started = true
            NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { SettingsSync.shared.changed() }
            }
        }
        cloud.synchronize()
        pull()
        checkAccount()
    }

    private func checkAccount() {
        Task {
            let state = await CloudStatus.text()
            problem = state == "On" ? nil : "iCloud isn't available on this device (\(state.lowercased())). Settings sync when it is."
        }
    }

    private func snapshot() -> NSDictionary {
        Self.keys.reduce(into: [String: Any]()) { $0[$1.key] = defaults.object(forKey: $1.key) ?? $1.value } as NSDictionary
    }

    private func changed() {
        guard isEnabled, !applying else { return }
        let now = snapshot()
        guard now != last else { return }
        last = now
        localModified = Self.now
        pendingWrite?.cancel()
        pendingWrite = Task {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { write() }
        }
    }

    private func pull() {
        let remote = cloud.dictionary(forKey: Self.document)
        if adoptsFirst, remote != nil {
            adoptsFirst = false
            isEnabled = true // starts, and pulls again
            return
        }
        guard isEnabled else { return }
        guard let remote, let date = remote["updatedAt"] as? Date, let settings = remote["settings"] as? [String: Any] else { return write() }
        if let localModified {
            if localModified > date { return write() }
            if localModified == date { return }
        }
        apply(settings, from: remote["updatedBy"] as? String ?? "another device", date: date)
    }

    private func write() {
        let date = localModified ?? Self.now
        localModified = date
        cloud.set(["updatedAt": date, "updatedBy": Self.deviceName, "settings": snapshot()], forKey: Self.document)
        cloud.synchronize()
        status = "Sent to iCloud at \(Date.now.formatted(date: .omitted, time: .shortened))"
    }

    private func apply(_ settings: [String: Any], from device: String, date: Date) {
        applying = true
        pendingWrite?.cancel()
        for (key, value) in settings where Self.keys[key] != nil { defaults.set(value, forKey: key) }
        localModified = date
        last = snapshot()
        onApply?()
        // Views that write a setting back while redrawing still count as adopting it.
        DispatchQueue.main.async { self.last = self.snapshot(); self.applying = false }
        status = "Updated from \(device) at \(Date.now.formatted(date: .omitted, time: .shortened))"
    }

    /// Whole seconds, so a date reads back the same from iCloud.
    private static var now: Date { Date(timeIntervalSinceReferenceDate: Date.now.timeIntervalSinceReferenceDate.rounded(.up)) }

    private static var deviceName: String {
        #if os(macOS)
        Host.current().localizedName ?? "a Mac"
        #else
        UIDevice.current.name
        #endif
    }
}

/// The switch and what it last did, for a Form.
struct SettingsSyncSection: View {
    @ObservedObject private var sync = SettingsSync.shared
    let title: String
    let footer: String

    var body: some View {
        Section {
            Toggle(title, isOn: $sync.isEnabled)
            if sync.isEnabled {
                LabeledContent {
                    Button("Sync Now") { sync.syncNow() }
                } label: {
                    Text(sync.problem ?? sync.status ?? "Up to date")
                        .font(.caption).foregroundStyle(sync.problem == nil ? Color.secondary : .orange)
                }
            }
        } header: { Text("Settings Sync") } footer: {
            Text(footer).font(.caption).foregroundStyle(.secondary)
        }
    }
}
