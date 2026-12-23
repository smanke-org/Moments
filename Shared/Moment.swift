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
        let facts = [weatherLine, altitudeLine].compactMap { $0 }.joined(separator: " · ")
        return [facts, note.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }
}

@MainActor
enum Store {
    nonisolated static let cloudContainer = "iCloud.com.maclive.Moments"

    private static var opened: ModelContainer?

    static var container: ModelContainer {
        if let opened { return opened }
        do {
            let container = try ModelContainer(for: Moment.self, configurations:
                ModelConfiguration(cloudKitDatabase: .private(cloudContainer)))
            opened = container
            return container
        } catch { fatalError("Could not open the moments store: \(error)") }
    }

    /// The next use opens the store again, which makes it fetch from iCloud.
    static func close() { opened = nil }
}
