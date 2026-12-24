import SwiftData
import SwiftUI

@main
struct MomentsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        #if DEBUG
        if DemoMoments.isOn {
            DemoMoments.open()
            if CommandLine.arguments.contains("-demoDetail") { AppState.shared.momentToOpen = DemoMoments.newest }
        }
        if ProcessInfo.processInfo.arguments.contains("-useShortcut") { UserDefaults.standard.set(true, forKey: journalUsesShortcutKey) }
        if ProcessInfo.processInfo.arguments.contains("-seedSample") { SampleMoment.insert() }
        if ProcessInfo.processInfo.arguments.contains("-selfTest") { Task { await SelfTest.run() } }
        if ProcessInfo.processInfo.arguments.contains("-testRefresh") {
            Task {
                try? await Task.sleep(for: .seconds(3))
                @MainActor func count() -> Int { (try? Store.container.mainContext.fetchCount(FetchDescriptor<Moment>())) ?? -1 }
                print("REFRESHTEST before", count())
                await SyncWatcher.shared.refresh()
                print("REFRESHTEST after", count(), SyncWatcher.shared.refreshProblem ?? "ok", "settings sync:", SettingsSync.shared.isEnabled)
                for _ in 0..<3 {
                    await SyncWatcher.shared.testReopen()
                    try? await Task.sleep(for: .seconds(2))
                }
                print("REFRESHTEST reopened three times, moments:", count())
            }
        }
        if let path = UserDefaults.standard.string(forKey: "testUpgrade") { Store.testUpgrade(of: URL(filePath: path)) }
        #if os(iOS)
        if ProcessInfo.processInfo.arguments.contains("-testArrival") {
            Task { await ArrivalMonitor.shared.testArrival() }
        }
        #endif
        if ProcessInfo.processInfo.arguments.contains("-testSync") {
            // Adds a temporary moment, then deletes it, to watch both arrive on the Mac.
            Task { @MainActor in
                let context = Store.container.mainContext
                let moment = Moment(date: .now, coordinate: .init(latitude: 0, longitude: 0), altitude: nil)
                moment.placeName = "SYNC TEST"
                try? await Task.sleep(for: .seconds(4))
                context.insert(moment)
                for color in [UIColor.red, .green, .blue] {
                    moment.addPhoto(UIGraphicsImageRenderer(size: .init(width: 300, height: 200)).jpegData(withCompressionQuality: 0.8) { color.setFill(); $0.fill(.init(x: 0, y: 0, width: 300, height: 200)) })
                }
                moment.markJournaled()
                try? context.save(); print("SYNCTEST added", Date.now)
                try? await Task.sleep(for: .seconds(20))
                context.delete(moment); try? context.save(); print("SYNCTEST deleted", Date.now)
                try? await Task.sleep(for: .seconds(8))
                print("SYNCTEST done")
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-testWeather") {
            // Not saved: only prints whether WeatherKit answers.
            Task { @MainActor in
                let probe = Moment(date: .now.addingTimeInterval(-3600),
                                   coordinate: .init(latitude: 37.8199, longitude: -122.4783), altitude: nil)
                await CaptureService.fillWeather(of: probe)
                print("WEATHERTEST", probe.weatherLine ?? "none", "|", probe.weatherProblem ?? "ok")
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                // Nil for an instant while Refresh reopens the store.
                if let container = SyncWatcher.shared.container { MomentListView().modelContainer(container) } else { Color.clear }
            }
            #if os(iOS)
            .onAppear { AppLook.apply() }
            #endif
        }
    }
}

/// What a button outside the app, or a notification, asked the app to show.
@MainActor @Observable
final class AppState {
    static let shared = AppState()
    var captureRequested = false
    var momentToOpen: Moment?
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if DEBUG
        if DemoMoments.isOn { return true }
        #endif
        // Before anything saves a setting: none saved means a brand-new install.
        let newInstall = (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]).isEmpty
        #if os(iOS)
        SettingsSync.shared.onApply = { AppLook.apply() }
        #endif
        SettingsSync.shared.launch(newInstall: newInstall)
        SyncWatcher.shared.start()
        #if os(iOS)
        // iOS may launch the app in the background just to report an arrival.
        ArrivalMonitor.shared.start()
        WatchLink.shared.start()
        #endif
        return true
    }
}

#if DEBUG
/// Simulator test data: a past moment with a photo, away from the current location.
@MainActor
enum SampleMoment {
    static func insert() {
        let moment = Moment(date: ISO8601DateFormatter().date(from: "2026-12-20T16:35:00-08:00")!,
                            coordinate: .init(latitude: 37.8199, longitude: -122.4783), altitude: 67)
        moment.placeName = "Golden Gate Bridge"
        moment.temperatureC = 14.4
        moment.condition = "Partly Cloudy"
        moment.conditionSymbol = "cloud.sun"
        moment.windKph = 19
        moment.note = "Sample moment for testing."
        moment.setPhoto(UIGraphicsImageRenderer(size: .init(width: 1200, height: 900)).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.systemIndigo.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
            ("SAMPLE PHOTO" as NSString).draw(at: .init(x: 80, y: 680), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 90), .foregroundColor: UIColor.white])
        })
        Store.container.mainContext.insert(moment)
        try? Store.container.mainContext.save()
    }
}
#endif
