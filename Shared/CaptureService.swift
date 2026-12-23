import CoreLocation
import MapKit
import SwiftData
import WeatherKit

enum CaptureError: LocalizedError {
    case locationDenied, noLocation

    var errorDescription: String? {
        switch self {
        case .locationDenied: "Moments isn't allowed to use your location. You can change that in Settings."
        case .noLocation: "Couldn't find your location. Try again in a moment."
        }
    }
}

struct Arrival {
    var date: Date
    var coordinate: CLLocationCoordinate2D
    var placeName: String?
}

@MainActor
enum CaptureService {
    /// Saves the place first, so a weather or network failure never loses a moment.
    static func capture() async throws -> Moment {
        let fix = try await currentLocation()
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
        let moment = Moment(date: arrival.date, coordinate: arrival.coordinate, altitude: nil)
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

    static func placeName(for location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location),
              let item = try? await request.mapItems.first else { return nil }
        return item.name ?? item.address?.shortAddress
    }

    /// Waits up to 12 seconds for a precise fix, then settles for the best one seen.
    private static func currentLocation() async throws -> CLLocation {
        let manager = CLLocationManager()
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        let search = Task { () throws -> CLLocation? in
            var best: CLLocation?
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if update.authorizationDenied || update.authorizationDeniedGlobally { throw CaptureError.locationDenied }
                    guard let fix = update.location, fix.timestamp.timeIntervalSinceNow > -30 else { continue }
                    if best.map({ fix.horizontalAccuracy <= $0.horizontalAccuracy }) ?? true { best = fix }
                    if fix.horizontalAccuracy <= 25 { break }
                }
            } catch is CancellationError {}
            return best
        }
        let timeout = Task {
            // Don't count the time spent answering the permission prompt.
            while manager.authorizationStatus == .notDetermined { try await Task.sleep(for: .milliseconds(300)) }
            try await Task.sleep(for: .seconds(12))
            search.cancel()
        }
        defer { timeout.cancel() }
        guard let fix = try await search.value else { throw CaptureError.noLocation }
        return fix
    }
}
