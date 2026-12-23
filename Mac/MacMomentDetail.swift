import CoreTransferable
import MapKit
import SwiftUI
import UniformTypeIdentifiers

struct MacMomentDetail: View {
    @Bindable var moment: Moment
    @State private var isRetrying = false
    @State private var choosePhoto = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let image = moment.image(maxPixels: 2000), let data = moment.photo {
                    image.resizable().scaledToFit()
                        .frame(maxHeight: 420)
                        .clipShape(.rect(cornerRadius: 12))
                        .draggable(DraggedPhoto(data: data)) { image.resizable().scaledToFit().frame(width: 160) }
                        .help("Drag the photo into Journal or any other app")
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(moment.title).font(.largeTitle.bold())
                    Text(moment.date.formatted(date: .complete, time: .shortened)).foregroundStyle(.secondary)
                    if let weather = moment.weatherLine {
                        Label(weather, systemImage: moment.conditionSymbol ?? "cloud")
                    } else {
                        HStack {
                            Text(moment.weatherProblem ?? "No weather yet").foregroundStyle(.secondary)
                            Button("Try Again") {
                                isRetrying = true
                                Task { await CaptureService.fillDetails(of: moment); isRetrying = false }
                            }
                            .disabled(isRetrying)
                        }
                    }
                    if let altitude = moment.altitudeLine { Label(altitude, systemImage: "mountain.2") }
                }
                .textSelection(.enabled)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notes").font(.headline)
                    TextField("Add notes anytime", text: $moment.note, axis: .vertical)
                        .lineLimit(5...)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
                }
                Map(initialPosition: .region(.init(center: moment.location.coordinate,
                                                   latitudinalMeters: 700, longitudinalMeters: 700))) {
                    Marker(moment.title, coordinate: moment.location.coordinate)
                }
                .frame(height: 240)
                .clipShape(.rect(cornerRadius: 12))
                Link("\u{F8FF} Weather and other data sources", destination: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
                    .font(.footnote)
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .toolbar {
            Button(moment.photo == nil ? "Add Photo" : "Replace Photo", systemImage: "photo.badge.plus") { choosePhoto = true }
                .help(moment.photo == nil ? "Add a photo" : "Replace the photo")
            Button("Copy Text", systemImage: "doc.on.doc") { JournalShare.copy(moment) }.help("Copy the text")
            if moment.photo == nil {
                Button("Add to Journal", systemImage: "square.and.pencil") { JournalShare.add(moment) }
                    .help("Start a Journal entry with this moment")
            } else {
                Menu("Add to Journal", systemImage: "square.and.pencil") {
                    Button("With Photo") { JournalShare.add(moment) }
                    Button("With Map") { JournalShare.add(moment, withMap: true) }
                } primaryAction: { JournalShare.add(moment) }
                .help("Start a Journal entry with the photo, or hold for the map (Journal takes one or the other)")
            }
        }
        .fileImporter(isPresented: $choosePhoto, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result, url.startAccessingSecurityScopedResource() else { return }
            defer { url.stopAccessingSecurityScopedResource() }
            guard let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data) else { return }
            moment.setPhoto(bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]))
        }
    }
}

struct DraggedPhoto: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.data }.suggestedFileName("moment.jpeg")
    }
}

/// Hands a moment to Journal's own share sheet. Journal keeps either a photo or a place
/// from one share, never both, and drops the photo silently when it gets the two.
@MainActor
enum JournalShare {
    private static func items(for moment: Moment, withMap: Bool) -> [Any] {
        let provider = NSItemProvider()
        let data: Data?, type: String
        if let photo = moment.photo, !withMap {
            (data, type) = (photo, UTType.jpeg.identifier)
            provider.suggestedName = "moment.jpeg"
        } else {
            let mapItem = MKMapItem(location: moment.location, address: nil)
            mapItem.name = moment.title
            data = try? NSKeyedArchiver.archivedData(withRootObject: mapItem, requiringSecureCoding: true)
            type = "com.apple.mapkit.map-item"
        }
        guard let data else { return [moment.shareText] }
        provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { $0(data, nil); return nil }
        return [moment.shareText, provider]
    }

    static func add(_ moment: Moment, withMap: Bool = false) {
        let items = items(for: moment, withMap: withMap)
        if let journal = NSSharingService(named: .init("com.apple.journal.JournalShareExtension")), journal.canPerform(withItems: items) {
            journal.perform(withItems: items)
        } else if let view = NSApp.keyWindow?.contentView {
            NSSharingServicePicker(items: items).show(relativeTo: .zero, of: view, preferredEdge: .minY)
        }
    }

    static func copy(_ moment: Moment) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(moment.shareText, forType: .string)
    }
}
