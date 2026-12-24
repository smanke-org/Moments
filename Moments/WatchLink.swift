#if os(iOS)
import SwiftData
import WatchConnectivity

/// Receives captures from the watch. Each has an ID, so one that arrives twice is saved once.
@MainActor
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Returns what the watch shows: the place and the weather.
    @discardableResult
    static func save(_ capture: WatchCapture) async throws -> [String: String] {
        let id = capture.id
        let context = Store.container.mainContext
        let known = try context.fetch(FetchDescriptor<Moment>(predicate: #Predicate { $0.id == id })).first
        let moment: Moment
        if let known { moment = known } else {
            moment = try await CaptureService.save(arrival: Arrival(
                id: id, date: capture.date, coordinate: .init(latitude: capture.latitude, longitude: capture.longitude),
                placeName: nil, altitude: capture.altitude))
        }
        return ["title": moment.title, "weather": moment.weatherLine ?? ""]
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        if let asked = message[WatchCapture.refreshKey] as? String {
            Task { @MainActor in
                // The moment the watch is showing, or your newest one.
                let id = UUID(uuidString: asked)
                var newest = FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)])
                newest.fetchLimit = 1
                let context = Store.container.mainContext
                let shown = id.flatMap { id in try? context.fetch(FetchDescriptor<Moment>(predicate: #Predicate { $0.id == id })).first }
                guard let moment = try? shown ?? context.fetch(newest).first else { return replyHandler([:]) }
                replyHandler(["id": moment.id.uuidString, "title": moment.title, "weather": moment.weatherLine ?? ""])
            }
            return
        }
        guard let capture = WatchCapture(message: message) else { return replyHandler(["error": "unreadable"]) }
        Task { @MainActor in
            do { replyHandler(try await Self.save(capture)) } catch { replyHandler(["error": error.localizedDescription]) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo info: [String: Any]) {
        guard let capture = WatchCapture(message: info) else { return }
        Task { @MainActor in _ = try? await Self.save(capture) }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {}
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
#endif
