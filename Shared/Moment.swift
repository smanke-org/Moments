import CoreLocation
import Foundation
import SwiftData

@Model
final class Moment {
    // CloudKit needs a default for every value and can't enforce unique ones. Everything
    // personal is stored encrypted in iCloud; photos sync as assets, which always are.
    var id: UUID = UUID()
    var date: Date = Date.now
    @Attribute(.allowsCloudEncryption) var latitude: Double = 0
    @Attribute(.allowsCloudEncryption) var longitude: Double = 0
    /// Meters above sea level; nil when the fix had no usable altitude.
    @Attribute(.allowsCloudEncryption) var altitude: Double?
    @Attribute(.allowsCloudEncryption) var placeName: String?
    @Attribute(.allowsCloudEncryption) var note: String = ""
    @Attribute(.externalStorage) private(set) var photo: Data?
    /// Changes with the photo, so sync can tell without downloading it.
    private(set) var photoStamp: String?

    /// Every photo after the first. The first stays in `photo`, so moments saved before there
    /// could be several need no conversion, which two devices could otherwise both do.
    @Relationship(deleteRule: .cascade, inverse: \MomentPhoto.moment) var morePhotos: [MomentPhoto]?
    /// When it was last handed to Journal. Journal never says whether the entry was kept.
    var journaledAt: Date?

    @Attribute(.allowsCloudEncryption) var temperatureC: Double?
    @Attribute(.allowsCloudEncryption) var condition: String?
    @Attribute(.allowsCloudEncryption) var conditionSymbol: String?
    @Attribute(.allowsCloudEncryption) var windKph: Double?
    /// Why weather is missing, shown with a retry button.
    var weatherProblem: String?

    init(date: Date, coordinate: CLLocationCoordinate2D, altitude: Double?) {
        id = UUID()
        self.date = date
        latitude = coordinate.latitude
        longitude = coordinate.longitude
        self.altitude = altitude
        note = ""
    }

    func setPhoto(_ data: Data?) {
        photo = data
        photoStamp = UUID().uuidString
    }

    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }

    func matches(_ search: String) -> Bool {
        let words = search.split(separator: " ")
        let text = "\(title) \(note) \(condition ?? "") \(date.formatted(date: .complete, time: .omitted))"
        return words.allSatisfy { text.localizedStandardContains($0) }
    }

    /// Whole seconds, so the value reads back the same from iCloud.
    func markJournaled() { journaledAt = Date(timeIntervalSinceReferenceDate: Date.now.timeIntervalSinceReferenceDate.rounded()) }

    var title: String { placeName ?? String(format: "%.4f, %.4f", latitude, longitude) }

    var weatherLine: String? {
        guard let temperatureC, let condition else { return nil }
        let temperature = Measurement(value: temperatureC, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
        var parts = [temperature, condition]
        if let windKph {
            let wind = Measurement(value: windKph, unit: UnitSpeed.kilometersPerHour)
                .formatted(.measurement(width: .abbreviated, usage: .general, numberFormatStyle: .number.precision(.fractionLength(0))))
            parts.append("wind \(wind)")
        }
        return parts.joined(separator: ", ")
    }

    var altitudeLine: String? {
        guard let altitude else { return nil }
        let unit: UnitLength = Locale.current.measurementSystem == .us ? .feet : .meters
        let value = Measurement(value: altitude, unit: UnitLength.meters).converted(to: unit)
        return "Altitude " + value.formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    /// The text handed to Journal.
    var journalText: String {
        [factsLine, trimmedNote].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var factsLine: String { [weatherLine, altitudeLine].compactMap { $0 }.joined(separator: " · ") }
    var trimmedNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }
}

@Model
final class MomentPhoto {
    var id: UUID = UUID()
    var added: Date = Date.now
    @Attribute(.externalStorage) var data: Data?
    var moment: Moment?

    init(data: Data) {
        id = UUID()
        added = .now
        self.data = data
    }
}

/// A name you gave a place, used for anything captured there later.
@Model
final class NamedPlace {
    var id: UUID = UUID()
    @Attribute(.allowsCloudEncryption) var name: String = ""
    @Attribute(.allowsCloudEncryption) var latitude: Double = 0
    @Attribute(.allowsCloudEncryption) var longitude: Double = 0
    var changed: Date = Date.now

    init(name: String, coordinate: CLLocationCoordinate2D) {
        id = UUID()
        self.name = name
        latitude = coordinate.latitude
        longitude = coordinate.longitude
        changed = .now
    }

    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
}

@MainActor
enum Store {
    nonisolated static let cloudContainer = "iCloud.com.maclive.Moments"

    private static var opened: ModelContainer?

    static var container: ModelContainer {
        if let opened { return opened }
        do {
            let container = try ModelContainer(for: Moment.self, MomentPhoto.self, NamedPlace.self, configurations:
                configuration)
            opened = container
            return container
        } catch { fatalError("Could not open the moments store: \(error)") }
    }

    private static var configuration: ModelConfiguration {
        #if os(macOS)
        // Outside the sandbox the default place is shared by every app that doesn't choose one.
        let folder = URL.applicationSupportDirectory.appending(path: "Moments", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return ModelConfiguration(url: folder.appending(path: "Moments.store"), cloudKitDatabase: .private(cloudContainer))
        #else
        return ModelConfiguration(cloudKitDatabase: .private(cloudContainer))
        #endif
    }

    /// The next use opens the store again, which makes it fetch from iCloud.
    static func close() { opened = nil }

    #if DEBUG
    /// Tests run on an empty store in memory, never on real moments.
    static func useTemporary() {
        opened = try! ModelContainer(for: Moment.self, MomentPhoto.self, NamedPlace.self, configurations:
            ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    #if os(macOS)
    static func useWithoutCloud() throws {
        opened = try ModelContainer(for: Moment.self, MomentPhoto.self, NamedPlace.self, configurations:
            ModelConfiguration(url: configuration.url, cloudKitDatabase: .none))
    }
    #endif

    /// Opens a copy of a store from an older version, to check that it upgrades.
    static func testUpgrade(of url: URL) {
        do {
            let copy = try ModelContainer(for: Moment.self, MomentPhoto.self, NamedPlace.self, configurations:
                ModelConfiguration(url: url, cloudKitDatabase: .none))
            for moment in try copy.mainContext.fetch(FetchDescriptor<Moment>()) {
                print("UPGRADETEST", moment.title, moment.date, moment.weatherLine ?? "-", moment.pictures.map { $0.load()?.count ?? -1 })
                moment.addPhoto(Data([1, 2, 3]))
            }
            try copy.mainContext.save()
            print("UPGRADETEST saved, extra photos:", try copy.mainContext.fetchCount(FetchDescriptor<MomentPhoto>()))
        } catch { print("UPGRADETEST FAIL", error) }
    }
    #endif
}
