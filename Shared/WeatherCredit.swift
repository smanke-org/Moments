import SwiftUI
import WeatherKit

/// Apple's terms ask for its weather mark and a link to the data sources wherever its weather is
/// shown, in text that leaves the app too (App Review Guideline 5.2.5).
enum WeatherCredit {
    static let mark = "\u{F8FF} Weather"
    static let url = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!
    /// Spelled out as well, because the logo doesn't appear on other companies' devices.
    static let notice = "Weather data: \(mark) (Apple Weather). Other data sources: \(url.absoluteString)"

    @MainActor private static var known: WeatherAttribution?

    /// Asked for once per launch. Nil when Apple can't be reached; the text mark stands in.
    @MainActor static func attribution() async -> WeatherAttribution? {
        if known == nil { known = try? await WeatherService.shared.attribution }
        return known
    }
}

/// Apple's own mark, linked to its data sources. Never disappears: without the picture it's text.
struct WeatherCreditLink: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var attribution: WeatherAttribution?

    var body: some View {
        Link(destination: attribution?.legalPageURL ?? WeatherCredit.url) {
            HStack(spacing: 5) {
                if let attribution {
                    AsyncImage(url: colorScheme == .dark ? attribution.combinedMarkDarkURL : attribution.combinedMarkLightURL) { image in
                        image.resizable().scaledToFit()
                    } placeholder: { Text(WeatherCredit.mark) }
                    .frame(height: 13)
                } else { Text(WeatherCredit.mark) }
                Text("and other data sources")
            }
            .font(.caption)
            .foregroundStyle(Color.secondary)
        }
        .buttonStyle(.plain)
        .task { attribution = await WeatherCredit.attribution() }
        .accessibilityLabel("Weather from Apple Weather and other data sources")
        .accessibilityHint("Opens Apple's list of data sources")
    }
}
