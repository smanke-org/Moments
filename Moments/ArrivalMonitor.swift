#if os(iOS)
import CoreLocation
import SwiftData
import UserNotifications

enum ArrivalMode: String, CaseIterable, Identifiable {
    case off, newPlaces, everyStop
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: "Off"
        case .newPlaces: "New Places"
        case .everyStop: "Every Stop"
        }
    }
}

/// Offers to save a moment when you arrive somewhere. Uses iOS's visit reports, which come
/// a few minutes after you stop and cost little battery; nothing is saved until you say so.
@MainActor @Observable
final class ArrivalMonitor: NSObject, CLLocationManagerDelegate, UNUserNotificationCenterDelegate {
    static let shared = ArrivalMonitor()

    private(set) var locationStatus = CLAuthorizationStatus.notDetermined
    private(set) var notificationsDenied = false

    var mode: ArrivalMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "arrivalMode")
            if mode != .off { askPermission() }
            applyMode()
        }
    }

    @ObservationIgnored private let manager = CLLocationManager()
    private static let category = "arrival", saveAction = "save"
    private static let samePlaceMeters = 150.0

    override init() {
        mode = UserDefaults.standard.string(forKey: "arrivalMode").flatMap(ArrivalMode.init) ?? .off
        super.init()
        manager.delegate = self
        locationStatus = manager.authorizationStatus
    }

    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(
            identifier: Self.category,
            actions: [UNNotificationAction(identifier: Self.saveAction, title: "Save Moment")],
            intentIdentifiers: [])])
        applyMode()
        Task { await refreshNotificationStatus() }
    }

    func refreshNotificationStatus() async {
        notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    private func applyMode() {
        if mode == .off { manager.stopMonitoringVisits() } else { manager.startMonitoringVisits() }
    }

    private func askPermission() {
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            await refreshNotificationStatus()
            manager.requestAlwaysAuthorization()
        }
    }

    // MARK: Places already visited (kept on this device only)

    private var knownPlaces: [[Double]] {
        get { UserDefaults.standard.array(forKey: "knownPlaces") as? [[Double]] ?? [] }
        set { UserDefaults.standard.set(Array(newValue.suffix(1000)), forKey: "knownPlaces") }
    }

    func forgetPlaces() { knownPlaces = [] }

    private func isKnown(_ location: CLLocation) -> Bool {
        if knownPlaces.contains(where: { $0.count == 2 && location.distance(from: CLLocation(latitude: $0[0], longitude: $0[1])) < Self.samePlaceMeters }) { return true }
        let moments = (try? Store.container.mainContext.fetch(FetchDescriptor<Moment>())) ?? []
        return moments.contains { location.distance(from: $0.location) < Self.samePlaceMeters }
    }

    // MARK: Arrivals

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        // A visit with a departure date is a goodbye, not a hello.
        guard visit.departureDate == .distantFuture, visit.horizontalAccuracy >= 0 else { return }
        let coordinate = visit.coordinate
        let date = visit.arrivalDate == .distantPast ? Date.now : visit.arrivalDate
        Task { @MainActor in await self.arrived(at: coordinate, date: date) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.locationStatus = status }
    }

    private func arrived(at coordinate: CLLocationCoordinate2D, date: Date) async {
        guard mode != .off else { return }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let known = isKnown(location)
        if !known { knownPlaces.append([coordinate.latitude, coordinate.longitude]) }
        if mode == .newPlaces && known { return }

        let name = await CaptureService.placeName(for: location)
        let content = UNMutableNotificationContent()
        content.title = name.map { "You're at \($0)" } ?? "You're somewhere new"
        content.body = "Save this moment?"
        content.sound = .default
        content.categoryIdentifier = Self.category
        content.userInfo = ["latitude": coordinate.latitude, "longitude": coordinate.longitude,
                            "date": date.timeIntervalSince1970, "place": name ?? ""]
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    // MARK: Answers

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        guard action == "save" || action == UNNotificationDefaultActionIdentifier,
              let latitude = info["latitude"] as? Double, let longitude = info["longitude"] as? Double,
              let seconds = info["date"] as? Double else { return }
        let place = info["place"] as? String
        await save(Arrival(date: Date(timeIntervalSince1970: seconds),
                           coordinate: .init(latitude: latitude, longitude: longitude),
                           placeName: place?.isEmpty == false ? place : nil),
                   thenOpen: action == UNNotificationDefaultActionIdentifier)
    }

    private func save(_ arrival: Arrival, thenOpen: Bool) async {
        guard let moment = try? await CaptureService.save(arrival: arrival) else { return }
        if thenOpen { AppState.shared.momentToOpen = moment }
    }

    #if DEBUG
    /// Two arrivals at one spot: New Places should offer only the first.
    func testArrival() async {
        forgetPlaces()
        UserDefaults.standard.set(ArrivalMode.newPlaces.rawValue, forKey: "arrivalMode")
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        mode = .newPlaces
        let spot = CLLocationCoordinate2D(latitude: 40.7484, longitude: -73.9857)
        for _ in 0..<2 { await arrived(at: spot, date: .now.addingTimeInterval(-300)) }
        let shown = await UNUserNotificationCenter.current().deliveredNotifications()
        print("ARRIVALTEST", shown.count, shown.map(\.request.content.title))
    }
    #endif
}
#endif
