import AppIntents
import CoreLocation
import GeoToolbox
import SwiftData
import UniformTypeIdentifiers

/// What Shortcuts sees. The types are real ones (image, date, place), so Journal's
/// Create Entry action can take each property directly.
struct MomentEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Moment"
    static let defaultQuery = MomentQuery()

    let id: UUID
    @Property(title: "Title") var title: String
    @Property(title: "Journal Text") var journalText: String
    @Property(title: "Date") var date: Date
    @Property(title: "Photo") var photo: IntentFile?
    @Property(title: "Place") var place: PlaceDescriptor
    @Property(title: "Place Name") var placeName: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(date.formatted(date: .abbreviated, time: .shortened))")
    }

    @MainActor
    init(_ entry: JournalEntry) {
        let first = entry.moments[0]
        id = entry.id
        title = entry.title
        journalText = entry.text
        date = entry.date
        photo = entry.moments.lazy.compactMap { $0.cover?.load() }.first.map { IntentFile(data: $0, filename: "moment.jpg", type: .jpeg) }
        place = PlaceDescriptor(representations: [.coordinate(first.location.coordinate)], commonName: first.placeName)
        placeName = first.title
    }

    @MainActor
    init(_ moment: Moment) { self.init(JournalEntry(moment)) }
}

struct MomentQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [MomentEntity] {
        try identifiers.compactMap { try JournalPick.entry(for: $0) }.map { MomentEntity($0) }
    }

    @MainActor
    func suggestedEntities() async throws -> [MomentEntity] {
        var recent = FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        recent.fetchLimit = 20
        return try Store.container.mainContext.fetch(recent).map { MomentEntity($0) }
    }
}

enum MomentIntentError: Error, CustomLocalizedStringResourceConvertible {
    case empty
    var localizedStringResource: LocalizedStringResource { "There are no moments yet. Capture one in the Moments app first." }
}

struct GetLatestMomentIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Moment"
    static let description = IntentDescription("Gets the moment you captured most recently, and marks it as sent to Journal.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<MomentEntity> {
        let entry = try JournalPick.entry()
        entry.markSent()
        return .result(value: MomentEntity(entry))
    }
}

/// Returns the photos as a list of JPEGs on disk. Journal's Media Items silently
/// dropped a single in-memory image.
struct GetLatestMomentPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Moment Photo"
    static let description = IntentDescription("Gets the photos from the moment you captured most recently.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        let entry = try JournalPick.entry()
        // An empty list, not an error, so a shortcut still makes an entry without a photo.
        let files = try entry.photos.enumerated().map { index, photo in
            let url = URL.temporaryDirectory.appending(path: "moment-\(entry.id.uuidString)-\(index + 1).jpeg")
            try photo.write(to: url, options: .atomic)
            return IntentFile(fileURL: url, filename: url.lastPathComponent, type: .jpeg)
        }
        return .result(value: files)
    }
}
