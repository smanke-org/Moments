import AppIntents
import SwiftUI
import WidgetKit

@main
struct WatchWidgets: WidgetBundle {
    var body: some Widget {
        CaptureControl()
        CaptureComplication()
    }
}

/// For Control Center and the Action button on Apple Watch Ultra.
struct CaptureControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.maclive.Moments.watch.capture") {
            ControlWidgetButton(action: QuickCaptureIntent()) { Label("Capture Moment", systemImage: "mappin.and.ellipse") }
        }
        .displayName("Capture Moment")
        .description("Saves where you are and the weather.")
    }
}

struct CaptureComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CaptureComplication", provider: Provider()) { _ in ComplicationView() }
            .configurationDisplayName("Capture Moment")
            .description("Saves where you are and the weather with one tap.")
            .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }

    struct Entry: TimelineEntry { let date: Date }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now) }
        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            completion(Timeline(entries: [Entry(date: .now)], policy: .never))
        }
    }
}

private struct ComplicationView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: ZStack { AccessoryWidgetBackground(); Image(systemName: "mappin.and.ellipse").font(.title2) }
            case .accessoryCorner: Image(systemName: "mappin.and.ellipse").font(.title2).widgetLabel("Capture")
            default: Label("Capture Moment", systemImage: "mappin.and.ellipse").font(.headline)
            }
        }
        .widgetURL(URL(string: "moments://capture"))
        .containerBackground(.background, for: .widget)
    }
}
