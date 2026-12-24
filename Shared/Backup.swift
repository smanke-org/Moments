import CoreLocation
import Foundation
import SwiftData

/// A backup is an ordinary folder: moments.json, a readable Moments.txt and the photos.
@MainActor
enum Backup {
    struct File: Codable {
        var version = 1
        var moments: [Item]
        var places: [Place]
    }
    struct Item: Codable {
        var id: UUID, date: Date, latitude: Double, longitude: Double, altitude: Double?
        var placeName: String?, note: String
        var temperatureC: Double?, condition: String?, conditionSymbol: String?, windKph: Double?
        var journaledAt: Date?, photos: [String]
    }
    struct Place: Codable { var name: String, latitude: Double, longitude: Double }

    enum Problem: LocalizedError {
        case notABackup, tooNew
        var errorDescription: String? {
            switch self {
            case .notABackup: "That folder isn't a Moments backup. Choose the folder that has moments.json in it."
            case .tooNew: "That backup was made by a newer version of Moments."
            }
        }
    }

    /// Builds the folder in temporary storage; the caller moves it where the user wants it.
    static func make() throws -> URL {
        let context = Store.container.mainContext
        let folder = URL.temporaryDirectory.appending(path: "Moments Backup \(Date.now.formatted(.iso8601.year().month().day()))")
        let photoFolder = folder.appending(path: "Photos")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: photoFolder, withIntermediateDirectories: true)

        let moments = try context.fetch(FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date)]))
        let items = try moments.map { moment in
            let day = moment.date.formatted(.iso8601.year().month().day())
            let names = try moment.pictures.enumerated().compactMap { index, picture -> String? in
                guard let data = picture.load() else { return nil }
                let name = "\(day) \(moment.id.uuidString.prefix(8))-\(index + 1).jpeg"
                try data.write(to: photoFolder.appending(path: name))
                return name
            }
            return Item(id: moment.id, date: moment.date, latitude: moment.latitude, longitude: moment.longitude,
                        altitude: moment.altitude, placeName: moment.placeName, note: moment.note,
                        temperatureC: moment.temperatureC, condition: moment.condition,
                        conditionSymbol: moment.conditionSymbol, windKph: moment.windKph,
                        journaledAt: moment.journaledAt, photos: names)
        }
        let places = try context.fetch(FetchDescriptor<NamedPlace>())
            .map { Place(name: $0.name, latitude: $0.latitude, longitude: $0.longitude) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(File(moments: items, places: places)).write(to: folder.appending(path: "moments.json"))
        let text = moments.map { [$0.title, $0.date.formatted(date: .complete, time: .shortened), $0.journalText].filter { !$0.isEmpty }.joined(separator: "\n") }
        try Data(JournalEntry.credited(text.joined(separator: "\n\n---\n\n"), moments).utf8).write(to: folder.appending(path: "Moments.txt"))
        return folder
    }

    /// Adds what's missing and leaves every moment that's already here alone.
    static func restore(from folder: URL) throws -> (added: Int, present: Int) {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        guard let data = try? read(folder.appending(path: "moments.json")) else { throw Problem.notABackup }
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { throw Problem.notABackup }
        guard file.version <= 1 else { throw Problem.tooNew }

        // Read every photo first, so an unreadable one stops the restore before it changes anything.
        let context = Store.container.mainContext
        let known = Set(try context.fetch(FetchDescriptor<Moment>()).map(\.id))
        let missing = file.moments.filter { !known.contains($0.id) }
        let photos = try missing.map { item in
            try item.photos.map { try read(folder.appending(path: "Photos").appending(path: URL(filePath: $0).lastPathComponent)) }
        }
        for (item, pictures) in zip(missing, photos) {
            let moment = Moment(date: item.date, coordinate: .init(latitude: item.latitude, longitude: item.longitude), altitude: item.altitude)
            moment.id = item.id
            moment.placeName = item.placeName
            moment.note = item.note
            moment.temperatureC = item.temperatureC
            moment.condition = item.condition
            moment.conditionSymbol = item.conditionSymbol
            moment.windKph = item.windKph
            moment.journaledAt = item.journaledAt
            context.insert(moment)
            pictures.forEach(moment.addPhoto)
        }
        for place in file.places where PlaceNames.near(CLLocation(latitude: place.latitude, longitude: place.longitude)) == nil {
            context.insert(NamedPlace(name: place.name, coordinate: .init(latitude: place.latitude, longitude: place.longitude)))
        }
        try context.save()
        return (missing.count, file.moments.count - missing.count)
    }

    /// Coordinated, so a backup kept in iCloud Drive is downloaded first.
    private static func read(_ url: URL) throws -> Data {
        var problem: NSError?
        var result: Result<Data, Error> = .failure(Problem.notABackup)
        NSFileCoordinator().coordinate(readingItemAt: url, error: &problem) { ready in result = Result { try Data(contentsOf: ready) } }
        if let problem { throw problem }
        return try result.get()
    }
}
