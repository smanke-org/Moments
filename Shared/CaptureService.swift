import CoreLocation
import MapKit
import SwiftData
import WeatherKit

struct Arrival {
    /// Set by the watch, so a capture that reaches the phone twice is saved once.
    var id: UUID?
    var date: Date
    var coordinate: CLLocationCoordinate2D
    var placeName: String?
    var altitude: Double?
}

@MainActor
enum CaptureService {
    /// Saves the place first, so a weather or network failure never loses a moment.
    static func capture() async throws -> Moment {
        SyncWatcher.shared.saving += 1
        defer { SyncWatcher.shared.saving -= 1 }
        let fix = try await LocationFix.current()
        let moment = Moment(date: .now, coordinate: fix.coordinate,
                            altitude: fix.verticalAccuracy > 0 ? fix.altitude : nil)
        let context = Store.container.mainContext
        context.insert(moment)
        try context.save()
        JournalPick.clear()
        await fillDetails(of: moment)
        try context.save()
        return moment
    }

    /// Saves a place the phone already noticed, dated when you got there.
    static func save(arrival: Arrival) async throws -> Moment {
        SyncWatcher.shared.saving += 1
        defer { SyncWatcher.shared.saving -= 1 }
        let moment = Moment(date: arrival.date, coordinate: arrival.coordinate, altitude: arrival.altitude)
        if let id = arrival.id { moment.id = id }
        moment.placeName = arrival.placeName
        let context = Store.container.mainContext
        context.insert(moment)
        try context.save()
        JournalPick.clear()
        await fillDetails(of: moment)
        try context.save()
        return moment
    }

    static func fillDetails(of moment: Moment) async {
        if moment.placeName == nil { moment.placeName = await placeName(for: moment.location) }
        await fillWeather(of: moment)
    }

    /// Uses the hour the moment was captured, so it also works for later retries.
    static func fillWeather(of moment: Moment) async {
        do {
            let start = moment.date.addingTimeInterval(-3600)
            let hours = try await WeatherService.shared.weather(
                for: moment.location, including: .hourly(startDate: start, endDate: moment.date.addingTimeInterval(3600)))
            guard let hour = hours.forecast.min(by: {
                abs($0.date.timeIntervalSince(moment.date)) < abs($1.date.timeIntervalSince(moment.date))
            }) else {
                moment.weatherProblem = "No weather was available for that time."
                return
            }
            moment.temperatureC = hour.temperature.converted(to: .celsius).value
            moment.condition = hour.condition.description
            moment.conditionSymbol = hour.symbolName
            moment.windKph = hour.wind.speed.converted(to: .kilometersPerHour).value
            moment.weatherProblem = nil
        } catch {
            moment.weatherProblem = "Weather lookup failed: \(error.localizedDescription)"
        }
    }

    /// Your own name for the place if you gave it one, otherwise Apple's.
    static func placeName(for location: CLLocation) async -> String? {
        if let named = PlaceNames.near(location) { return named.name }
        return await lookedUpName(for: location)
    }

    static func lookedUpName(for location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location),
              let item = try? await request.mapItems.first else { return nil }
        return item.name ?? item.address?.shortAddress
    }
}
