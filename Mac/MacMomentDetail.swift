import CoreTransferable
import MapKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct MacMomentDetail: View {
    @Bindable var moment: Moment
    @State private var isRetrying = false
    @State private var choosePhoto = false
    @State private var isRenaming = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                let pictures = moment.pictures
                if pictures.count == 1 {
                    MacPicture(moment: moment, picture: pictures[0], maxPixels: 2000).frame(maxHeight: 420)
                } else if !pictures.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], alignment: .leading, spacing: 10) {
                        ForEach(pictures) { MacPicture(moment: moment, picture: $0, maxPixels: 800) }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(moment.title).font(.largeTitle.bold())
                        Button("Rename Place", systemImage: "pencil") { isRenaming = true }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).help("Rename this place")
                    }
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
                    if let sent = moment.journaledAt {
                        Label("Sent to Journal \(sent.formatted(date: .abbreviated, time: .shortened))", systemImage: "book.closed")
                    }
                }
                .textSelection(.enabled)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notes").font(.headline)
                    TextField("Add notes anytime", text: $moment.note, axis: .vertical)
                        .lineLimit(5...)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
                    VoiceNoteControl(moment: moment)
                }
                Map(initialPosition: .region(.init(center: moment.location.coordinate,
                                                   latitudinalMeters: 700, longitudinalMeters: 700))) {
                    Marker(moment.title, coordinate: moment.location.coordinate)
                }
                .frame(height: 240)
                .clipShape(.rect(cornerRadius: 12))
                Link("\(WeatherCredit.mark) and other data sources", destination: WeatherCredit.url)
                    .font(.footnote)
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .toolbar {
            Button("Add Photos", systemImage: "photo.badge.plus") { choosePhoto = true }.help("Add photos")
            Button("Copy Text", systemImage: "doc.on.doc") { JournalShare.copy(moment) }.help("Copy the text")
            let day = wholeDay(of: moment)
            if moment.photo == nil, day == nil {
                Button("Add to Journal", systemImage: "square.and.pencil") { JournalShare.add(JournalEntry(moment)) }
                    .help("Start a Journal entry with this moment")
            } else {
                Menu("Add to Journal", systemImage: "square.and.pencil") {
                    if moment.photo == nil {
                        Button("This Moment") { JournalShare.add(JournalEntry(moment)) }
                    } else {
                        Button("With Photos") { JournalShare.add(JournalEntry(moment)) }
                        Button("With Map") { JournalShare.add(JournalEntry(moment), withMap: true) }
                    }
                    if let day { Button("Whole Day (\(day.moments.count) Moments)") { JournalShare.add(day) } }
                } primaryAction: { JournalShare.add(JournalEntry(moment)) }
                .help("Start a Journal entry with this moment, or hold for more choices")
            }
        }
        .sheet(isPresented: $isRenaming) { RenamePlaceView(moment: moment) }
        .fileImporter(isPresented: $choosePhoto, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            for url in (try? result.get()) ?? [] where url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                guard let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data),
                      let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else { continue }
                moment.addPhoto(jpeg)
            }
        }
    }
}

private struct MacPicture: View {
    let moment: Moment
    let picture: Picture
    let maxPixels: Int

    var body: some View {
        if let image = picture.image(maxPixels: maxPixels) {
            image.resizable().scaledToFit()
                .clipShape(.rect(cornerRadius: 12))
                .draggable(DraggedPhoto(data: picture.load() ?? Data())) { image.resizable().scaledToFit().frame(width: 160) }
                .help("Drag the photo into Journal or any other app")
                .contextMenu { Button("Remove Photo", role: .destructive) { moment.removePicture(picture.id) } }
        }
    }
}

struct DraggedPhoto: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.data }.suggestedFileName("moment.jpeg")
    }
}

/// Opens the share menu, where Journal is a choice. Journal keeps either photos or a place
/// from one share, never both, and drops the photos silently when it gets the two.
@MainActor
enum JournalShare {
    private static func provider(_ data: Data, type: String, name: String? = nil) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = name
        provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { $0(data, nil); return nil }
        return provider
    }

    private static func items(for entry: JournalEntry, withMap: Bool) -> [Any] {
        let photos = withMap ? [] : entry.photos
        if !photos.isEmpty {
            return [entry.shareText] + photos.enumerated().map { provider($1, type: UTType.jpeg.identifier, name: "moment-\($0 + 1).jpeg") }
        }
        let mapItem = MKMapItem(location: entry.moments[0].location, address: nil)
        mapItem.name = entry.moments[0].title
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: mapItem, requiringSecureCoding: true) else { return [entry.shareText] }
        return [entry.shareText, provider(data, type: MKMapItemTypeIdentifier)]
    }

    static func add(_ entry: JournalEntry, withMap: Bool = false) {
        if let sent = entry.alreadySent {
            let alert = NSAlert()
            alert.messageText = "Send to Journal Again?"
            let when = sent.formatted(date: .abbreviated, time: .shortened)
            alert.informativeText = entry.moments.count == 1 ? "You sent this moment on \(when)."
                : "At least one of these moments was already sent, most recently on \(when)."
            alert.addButton(withTitle: "Send Again")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: \.isVisible), let view = window.contentView else { return }
        Delegate.shared.moments = entry.moments.map(\.id)
        let picker = NSSharingServicePicker(items: items(for: entry, withMap: withMap))
        picker.delegate = Delegate.shared
        self.picker = picker
        let mouse = view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let spot = view.bounds.contains(mouse) ? mouse : NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        picker.show(relativeTo: NSRect(origin: spot, size: .init(width: 1, height: 1)), of: view, preferredEdge: .minY)
    }

    private static var picker: NSSharingServicePicker?

    static func copy(_ moment: Moment) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(JournalEntry(moment).shareText, forType: .string)
    }

    /// Marks moments once Journal accepts them. Keeps IDs, since the store can reopen meanwhile.
    private final class Delegate: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
        static let shared = Delegate()
        var moments: [UUID] = []

        func sharingServicePicker(_ picker: NSSharingServicePicker, delegateFor service: NSSharingService) -> NSSharingServiceDelegate? {
            service.title.localizedCaseInsensitiveContains("journal") ? self : nil
        }

        func sharingService(_ service: NSSharingService, didShareItems items: [Any]) {
            let ids = moments
            Task { @MainActor in
                let context = Store.container.mainContext
                (try? context.fetch(FetchDescriptor<Moment>(predicate: #Predicate { ids.contains($0.id) })))?.forEach { $0.markJournaled() }
                try? context.save()
            }
        }
    }
}
