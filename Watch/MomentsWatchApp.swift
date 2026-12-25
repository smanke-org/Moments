import SwiftUI

@main
struct MomentsWatchApp: App {
    init() {
        PhoneLink.shared.start()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { PhoneLink.shared.showDemo() }
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-demo") }) { ActionButton.shared.showDemo() }
        if ProcessInfo.processInfo.arguments.contains("-testPress") { Task { _ = try? await CaptureWorkoutIntent().perform() } }
        if ProcessInfo.processInfo.arguments.contains("-testRefresh") {
            Task {
                try? await Task.sleep(for: .seconds(4))
                await PhoneLink.shared.refresh()
                print("REFRESHTEST", PhoneLink.shared.last?.title ?? "-", "|", PhoneLink.shared.last?.detail ?? "-")
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack { WatchCaptureView() }.onOpenURL { if $0.host() == "capture" { AppState.shared.captureRequested = true } }
        }
    }
}

struct WatchCaptureView: View {
    @State private var link = PhoneLink.shared
    @State private var app = AppState.shared
    @State private var actionButton = ActionButton.shared
    @State private var showsCredit = false

    var body: some View {
        VStack(spacing: 10) {
            Button { app.capture(from: "app") } label: {
                // Side by side when the lines below leave too little height.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 6) { buttonIcon.font(.largeTitle); buttonText }
                    HStack(spacing: 8) { buttonIcon.font(.title2); buttonText }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.roundedRectangle(radius: 24))
            status.font(.footnote).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8).frame(minHeight: 44)
            if actionButton.needsSetup, !app.isCapturing {
                Button("Set Up Action Button") { Task { await actionButton.setUp() } }
                    .buttonStyle(.plain).font(.footnote).foregroundStyle(.blue)
            }
        }
        .navigationTitle("Moments")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { Task { await link.refresh() } } label: {
                    if link.isRefreshing { ProgressView() } else { Label("Refresh", systemImage: "arrow.clockwise") }
                }
                .disabled(link.isRefreshing || app.isCapturing)
            }
        }
        .sheet(isPresented: $showsCredit) { WeatherCreditView() }
    }

    private var buttonIcon: some View { Image(systemName: "mappin.and.ellipse") }
    private var buttonText: some View { Text(app.isCapturing ? "Capturing…" : "Capture").font(.headline) }

    @ViewBuilder private var status: some View {
        if let problem = app.problem { Text(problem).foregroundStyle(.orange) }
        else if app.isCapturing { Text("Finding where you are").foregroundStyle(.secondary) }
        else if let last = link.last {
            VStack(spacing: 1) {
                Text(last.title).bold()
                Text(last.detail).foregroundStyle(.secondary)
                if last.showsWeather {
                    Button("\u{F8FF} Weather") { showsCredit = true }
                        .buttonStyle(.plain).font(.caption2).foregroundStyle(.secondary)
                        .accessibilityLabel("Apple Weather, data sources")
                }
            }
        } else { Text("Saves the place, time and weather").foregroundStyle(.secondary) }
    }
}

private struct WeatherCreditView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("\u{F8FF} Weather").font(.headline)
                Text("Weather comes from Apple Weather and other data sources, listed at:")
                Link("weatherkit.apple.com/legal-attribution.html", destination: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
