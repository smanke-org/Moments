#if os(macOS)
import AppKit
#endif
import CloudKit
import CoreData
import SwiftData

/// Keeps the Mac app current while it's open, and does Refresh everywhere.
///
/// SwiftData fetches from iCloud at launch, but on the Mac it often doesn't when another
/// device uploads later, and there's no call to ask for a fetch. So this reads the records
/// iCloud has, compares them with the moments here, and reopens the store when they differ,
/// which fetches. Comparing contents also keeps this Mac's own edits from causing a reopen.
@MainActor @Observable
final class SyncWatcher {
    static let shared = SyncWatcher()

    /// Nil for an instant while the store reopens.
    private(set) var container: ModelContainer? = Store.container
    /// Kept here because the views are rebuilt when the store reopens.
    var selectedID: UUID?
    var search = ""
    /// Reopening would cut off a voice note.
    @ObservationIgnored var isRecording = false
    /// Captures being saved. Their moment belongs to the open store, so it mustn't be reopened.
    @ObservationIgnored var saving = 0

    private(set) var isRefreshing = false
    /// Why the last Refresh didn't work.
    var refreshProblem: String?
    private(set) var lastRefreshed: Date?

    /// What tells one version of a moment from another; photos are compared by their stamp.
    private struct Snapshot: Equatable {
        var note: String, placeName: String?, condition: String?, photoStamp: String?, sent: Bool
    }

    /// SwiftData's own container, taken from its sync events; the only way to let go of a store.
    @ObservationIgnored private weak var core: NSPersistentCloudKitContainer?
    @ObservationIgnored private let database = CKContainer(identifier: Store.cloudContainer).privateCloudDatabase
    private static let zone = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone")

    @ObservationIgnored private var token: CKServerChangeToken?
    @ObservationIgnored private var ids: [String: UUID] = [:]
    @ObservationIgnored private var remote: [UUID: Snapshot] = [:]
    @ObservationIgnored private var others: Set<UUID> = []
    @ObservationIgnored private var remotelyDeleted: Set<UUID> = []
    /// Rises with every change in iCloud, so one difference causes one reopen at most.
    @ObservationIgnored private var version = 0
    @ObservationIgnored private var reopenedAtVersion = 0
    @ObservationIgnored private var differsSince: Date?

    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var lastKey = Date.distantPast
    @ObservationIgnored private var lastCheck = Date.distantPast

    func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main) { note in
            guard let core = note.object as? NSPersistentCloudKitContainer else { return }
            // An event also appears here when another device uploads, so look right away.
            MainActor.assumeIsolated { SyncWatcher.shared.core = core; SyncWatcher.shared.lastCheck = .distantPast }
        }
        #if os(macOS)
        center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SyncWatcher.shared.lastCheck = .distantPast }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { SyncWatcher.shared.lastKey = .now }
            return event
        }
        Task {
            while true {
                try? await Task.sleep(for: .seconds(1))
                if Date.now.timeIntervalSince(lastCheck) >= (NSApp.isActive ? 15 : 60) { await fetchChanges() }
                await reopenIfNeeded()
            }
        }
        #endif
    }

    /// Refresh, from the button, the menu or pulling the list down: asks iCloud what has changed
    /// now, and if this device is behind, opens the store again so it catches up.
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        refreshProblem = nil
        if let context = container?.mainContext, context.hasChanges { try? context.save() }
        guard (try? await CKContainer(identifier: Store.cloudContainer).accountStatus()) == .available else {
            refreshProblem = "Moments can't reach iCloud. Check that you're signed in and online."
            return
        }
        while isChecking { try? await Task.sleep(for: .milliseconds(100)) }
        if let error = await fetchChanges() {
            refreshProblem = "iCloud didn't answer: \(error.localizedDescription)"
            return
        }
        if await caughtUp(within: 2) { lastRefreshed = .now; return }
        guard canReopen else {
            refreshProblem = "Finish what's open, then refresh again."
            return
        }
        await reopen()
        if await caughtUp(within: 20) { lastRefreshed = .now }
        else { refreshProblem = "iCloud is still sending changes. They'll appear as they arrive." }
    }

    private func caughtUp(within seconds: Int) async -> Bool {
        for _ in 0..<(seconds * 4) {
            if !differs() { return true }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return !differs()
    }

    /// Never pulls the store out from under a sheet, a voice note or a capture.
    private var canReopen: Bool {
        guard !isRecording, saving == 0 else { return false }
        #if os(macOS)
        return NSApp.modalWindow == nil && !NSApp.windows.contains { $0.attachedSheet != nil }
        #else
        return true
        #endif
    }

    @discardableResult
    private func fetchChanges() async -> Error? {
        guard !isChecking else { return nil }
        isChecking = true
        defer { isChecking = false }
        lastCheck = .now
        do {
            var more = true
            while more {
                let result = try await database.recordZoneChanges(
                    inZoneWith: Self.zone, since: token,
                    desiredKeys: ["CD_id", "CD_note", "CD_placeName", "CD_condition", "CD_photoStamp", "CD_journaledAt"])
                for (recordID, change) in result.modificationResultsByID {
                    guard let record = try? change.get().record,
                          let id = (record["CD_id"] as? String).flatMap(UUID.init(uuidString:)) else { continue }
                    ids[recordID.recordName] = id
                    remotelyDeleted.remove(id)
                    // Later photos and place names only need to be here; the moments are compared.
                    guard record.recordType == "CD_Moment" else {
                        others.insert(id)
                        version += 1
                        continue
                    }
                    remote[id] = Snapshot(note: record.encryptedValues["CD_note"] as? String ?? "",
                                          placeName: record.encryptedValues["CD_placeName"] as? String,
                                          condition: record.encryptedValues["CD_condition"] as? String,
                                          photoStamp: record["CD_photoStamp"] as? String,
                                          sent: record["CD_journaledAt"] != nil)
                    version += 1
                }
                for deletion in result.deletions {
                    guard let id = ids.removeValue(forKey: deletion.recordID.recordName) else { continue }
                    remote[id] = nil
                    others.remove(id)
                    remotelyDeleted.insert(id)
                    version += 1
                }
                token = result.changeToken
                more = result.moreComing
            }
        } catch {
            if (error as? CKError)?.code == .changeTokenExpired { token = nil; ids = [:]; remote = [:]; others = [] }
            log("check failed: \(error)")
            // Nothing has been saved to iCloud yet, so there is nothing to be behind on.
            if (error as? CKError)?.code == .zoneNotFound { return nil }
            return error
        }
        return nil
    }

    private func differs() -> Bool {
        guard let moments = try? container?.mainContext.fetch(FetchDescriptor<Moment>()) else { return false }
        let here = Dictionary(moments.map { ($0.id, Snapshot(note: $0.note, placeName: $0.placeName, condition: $0.condition, photoStamp: $0.photoStamp, sent: $0.journaledAt != nil)) },
                              uniquingKeysWith: { first, _ in first })
        // A moment deleted here stays in `remote` until that deletion uploads and comes back.
        let context = container?.mainContext
        let extras = Set(((try? context?.fetch(FetchDescriptor<MomentPhoto>())) ?? []).map(\.id)
            + ((try? context?.fetch(FetchDescriptor<NamedPlace>())) ?? []).map(\.id))
        if !others.isSubset(of: extras) || !remotelyDeleted.isDisjoint(with: extras) { return true }
        return remote.contains { here[$0.key] != $0.value } || !remotelyDeleted.isDisjoint(with: here.keys)
    }

    /// Gives SwiftData a few seconds to catch up, or this Mac's edits to upload, before stepping
    /// in. Waits for a pause in typing, and never pulls the store out from under a sheet.
    private func reopenIfNeeded() async {
        guard version != reopenedAtVersion, differs() else { differsSince = nil; return }
        let since = differsSince ?? .now
        differsSince = since
        guard Date.now.timeIntervalSince(since) > 3, Date.now.timeIntervalSince(lastKey) > 6, canReopen else { return }
        await reopen()
    }

    private func reopen() async {
        log("reopening")
        reopenedAtVersion = version
        differsSince = nil
        if let context = container?.mainContext, context.hasChanges { try? context.save() }
        container = nil
        Store.close()
        // Let the views go first; they can't outlive their store. SwiftData keeps the old
        // container alive, and iCloud refuses a second one on the same file, so detach it.
        try? await Task.sleep(for: .milliseconds(Self.viewsGo))
        if let coordinator = core?.persistentStoreCoordinator {
            for store in coordinator.persistentStores {
                do { try coordinator.remove(store) } catch { log("couldn't detach: \(error)") }
            }
        }
        core = nil
        container = Store.container
    }

    #if os(macOS)
    private static let viewsGo = 50
    #else
    private static let viewsGo = 150
    #endif

    #if DEBUG
    /// What Refresh does when this device is behind.
    func testReopen() async { await reopen() }
    #endif

    private func log(_ text: String) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-logSync") { print(Date.now, text) }
        #endif
    }
}
