import AppIntents
import SwiftUI
import WidgetKit

@main
struct MomentsWidgets: WidgetBundle {
    var body: some Widget {
        CaptureControl()
        CaptureWidget()
    }
}

/// For Control Center, the Lock Screen's bottom corners and the Action button.
struct CaptureControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.maclive.Moments.capture") {
            ControlWidgetButton(action: QuickCaptureIntent()) {
                Label("Capture Moment", systemImage: "mappin.and.ellipse")
            }
        }
        .displayName("Capture Moment")
        .description("Saves where you are and the weather.")
    }
}

struct CaptureWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CaptureWidget", provider: Provider()) { _ in CaptureWidgetView() }
            .configurationDisplayName("Capture Moment")
            .description("Saves where you are and the weather with one tap.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }

    struct Entry: TimelineEntry { let date: Date }

    /// The button never changes, so one entry is enough.
    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now) }
        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            completion(Timeline(entries: [Entry(date: .now)], policy: .never))
        }
    }
}

private struct CaptureWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Button(intent: QuickCaptureIntent()) {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "mappin.and.ellipse").font(.title2)
                }
            case .accessoryRectangular:
                Label("Capture Moment", systemImage: "mappin.and.ellipse").font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            default:
                VStack(spacing: 10) {
                    Image(systemName: "mappin.and.ellipse").font(.largeTitle).foregroundStyle(.tint)
                    Text("Capture Moment").font(.headline).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Capture Moment")
        .containerBackground(.background, for: .widget)
    }
}
