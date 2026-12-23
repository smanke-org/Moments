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

    init(_ moment: Moment) {
        id = moment.id
        title = moment.title
        journalText = moment.journalText
        date = moment.date
        photo = moment.photo.map { IntentFile(data: $0, filename: "moment.jpg", type: .jpeg) }
        place = PlaceDescriptor(representations: [.coordinate(moment.location.coordinate)], commonName: moment.placeName)
        placeName = moment.title
    }
}

struct MomentQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [MomentEntity] {
        try Store.container.mainContext
            .fetch(FetchDescriptor<Moment>(predicate: #Predicate { identifiers.contains($0.id) }))
            .map(MomentEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [MomentEntity] {
        var recent = FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        recent.fetchLimit = 20
        return try Store.container.mainContext.fetch(recent).map(MomentEntity.init)
    }
}

enum MomentIntentError: Error, CustomLocalizedStringResourceConvertible {
    case empty
    var localizedStringResource: LocalizedStringResource { "There are no moments yet. Capture one in the Moments app first." }
}

struct GetLatestMomentIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Moment"
    static let description = IntentDescription("Gets the moment you captured most recently.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<MomentEntity> {
        var latest = FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        latest.fetchLimit = 1
        guard let moment = try Store.container.mainContext.fetch(latest).first else { throw MomentIntentError.empty }
        return .result(value: MomentEntity(moment))
    }
}

/// Returns the photo as a list holding one JPEG on disk. Journal's Media Items silently
/// dropped a single in-memory image.
struct GetLatestMomentPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Moment Photo"
    static let description = IntentDescription("Gets the photo from the moment you captured most recently.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        var latest = FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        latest.fetchLimit = 1
        guard let moment = try Store.container.mainContext.fetch(latest).first else { throw MomentIntentError.empty }
        // An empty list, not an error, so a shortcut still makes an entry without a photo.
        guard let photo = moment.photo else { return .result(value: []) }
        let url = URL.temporaryDirectory.appending(path: "moment-\(moment.id.uuidString).jpeg")
        try photo.write(to: url, options: .atomic)
        return .result(value: [IntentFile(fileURL: url, filename: url.lastPathComponent, type: .jpeg)])
    }
}
