import AppIntents

struct CaptureMomentIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture Moment"
    static let description = IntentDescription("Saves where you are and the weather right now.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<MomentEntity> {
        .result(value: MomentEntity(try await CaptureService.capture()))
    }
}

struct MomentShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CaptureMomentIntent(), phrases: ["Capture a moment in \(.applicationName)"],
                    shortTitle: "Capture Moment", systemImageName: "mappin.and.ellipse")
        AppShortcut(intent: GetLatestMomentIntent(), phrases: ["Get my latest moment from \(.applicationName)"],
                    shortTitle: "Latest Moment", systemImageName: "clock")
    }
}
