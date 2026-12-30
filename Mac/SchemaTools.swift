#if DEBUG
import CoreData
import SwiftData

/// CloudKit only learns a field when a record first uses it, so a moment without an altitude or a
/// renamed place would leave holes in the schema.
@MainActor
enum SchemaTools {
    nonisolated static func requested() -> Int32? {
        let words = CommandLine.arguments
        guard words.count > 1 else { return nil }
        return MainActor.assumeIsolated {
            switch words[1] {
            case "--init-schema": return run { try initialize() }
            case "--backup" where words.count > 2: return run { try backup(to: URL(filePath: words[2])) }
            case "--restore" where words.count > 2: return run { try restore(from: URL(filePath: words[2])) }
            default: return nil
            }
        }
    }

    private static func run(_ work: () throws -> Void) -> Int32 {
        do { try work(); print("ok"); return 0 } catch { print("failed:", error); return 1 }
    }

    /// Uses a store of its own, never the real moments.
    private static func initialize() throws {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: [Moment.self, MomentPhoto.self, NamedPlace.self]) else {
            throw CocoaError(.coreData)
        }
        let description = NSPersistentStoreDescription(url: .temporaryDirectory.appending(path: "schema-\(UUID().uuidString).store"))
        description.cloudKitContainerOptions = .init(containerIdentifier: Store.cloudContainer)
        description.shouldAddStoreAsynchronously = false
        let container = NSPersistentCloudKitContainer(name: "Moments", managedObjectModel: model)
        container.persistentStoreDescriptions = [description]
        var problem: Error?
        container.loadPersistentStores { problem = $1 }
        if let problem { throw problem }
        try container.initializeCloudKitSchema()
    }

    private static func backup(to folder: URL) throws {
        // With `-demo`: the made-up moments, for Apple's reviewer.
        if DemoMoments.isOn { DemoMoments.open() }
        try FileManager.default.moveItem(at: Backup.make(), to: folder)
    }

    /// Fills the store without iCloud; the release app uploads it the next time it opens. Run it with Moments closed.
    private static func restore(from folder: URL) throws {
        try Store.useWithoutCloud()
        print("added, already here:", try Backup.restore(from: folder))
    }
}
#endif
