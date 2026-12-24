import SwiftUI
import WatchConnectivity

/// Hands captures to the iPhone: directly when it answers, otherwise through a queue that
/// delivers when the two are next together. A capture is kept here until one of them works.
@MainActor @Observable
final class PhoneLink: NSObject, WCSessionDelegate {
    static let shared = PhoneLink()

    struct Status { var id: UUID, title: String, detail: String, showsWeather = false }
    private(set) var last: Status?
    #if DEBUG
    /// `-demo`: made-up, for screenshots.
    func showDemo() { last = Status(id: UUID(), title: "Baker Beach", detail: "57°F, Partly Cloudy", showsWeather: true) }
    #endif

    private var pending: [WatchCapture] {
        get { UserDefaults.standard.data(forKey: "pending").flatMap { try? JSONDecoder().decode([WatchCapture].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "pending") }
    }

    func start() {
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ capture: WatchCapture) {
        pending.append(capture)
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return queue(capture) }
        last = Status(id: capture.id, title: "Saved", detail: "Getting the weather…")
        session.sendMessage(capture.message, replyHandler: { reply in
            let title = reply["title"] as? String, weather = reply["weather"] as? String ?? ""
            Task { @MainActor in
                guard let title else { return self.queue(capture) }
                self.pending.removeAll { $0.id == capture.id }
                if self.last?.id == capture.id { self.last = Status(id: capture.id, title: title, detail: weather.isEmpty ? "Saved" : weather, showsWeather: !weather.isEmpty) }
            }
        }, errorHandler: { _ in Task { @MainActor in self.queue(capture) } })
    }

    private func queue(_ capture: WatchCapture) {
        last = Status(id: capture.id, title: "Saved", detail: "Your iPhone will add the details")
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(capture.message)
    }

    private(set) var isRefreshing = false

    /// Sends anything still waiting, then shows what the iPhone has.
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            session.activate()
            resend()
            last = pending.last.map { Status(id: $0.id, title: "Saved", detail: "Your iPhone isn't answering. It sends when it is.") }
                ?? Status(id: UUID(), title: "Can't reach your iPhone", detail: "Bring it near and try again")
            return
        }
        // The iPhone saves each capture once, so sending one that's also queued is safe.
        for capture in pending {
            if await ask(capture.message)?["title"] != nil { pending.removeAll { $0.id == capture.id } }
        }
        guard let reply = await ask([WatchCapture.refreshKey: last?.id.uuidString ?? ""]) else {
            last = Status(id: last?.id ?? UUID(), title: "Can't reach your iPhone", detail: "Try again in a moment")
            return
        }
        guard let title = reply["title"], let id = reply["id"].flatMap(UUID.init) else {
            last = Status(id: UUID(), title: "No moments yet", detail: "Tap Capture to save one")
            return
        }
        let weather = reply["weather"] ?? ""
        last = Status(id: id, title: title, detail: weather.isEmpty ? "Up to date" : weather, showsWeather: !weather.isEmpty)
    }

    private func ask(_ message: [String: Any]) async -> [String: String]? {
        await withCheckedContinuation { done in
            WCSession.default.sendMessage(message, replyHandler: { done.resume(returning: $0 as? [String: String]) },
                                          errorHandler: { _ in done.resume(returning: nil) })
        }
    }

    /// Anything still waiting that the system isn't already delivering.
    private func resend() {
        let moving = Set(WCSession.default.outstandingUserInfoTransfers.compactMap { WatchCapture(message: $0.userInfo)?.id })
        for capture in pending where !moving.contains(capture.id) { WCSession.default.transferUserInfo(capture.message) }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        Task { @MainActor in self.resend() }
    }

    nonisolated func session(_ session: WCSession, didFinish transfer: WCSessionUserInfoTransfer, error: Error?) {
        guard error == nil, let id = WatchCapture(message: transfer.userInfo)?.id else { return }
        Task { @MainActor in self.pending.removeAll { $0.id == id } }
    }
}
