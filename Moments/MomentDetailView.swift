import MapKit
import PhotosUI
import SwiftData
import SwiftUI

struct MomentDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var width
    @Bindable var moment: Moment
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var viewing: Picture?
    @State private var isRenaming = false
    @State private var journal = JournalButton()
    @State private var showCamera = false
    @State private var showShare = false
    @State private var isRetrying = false

    var body: some View {
        Form {
            Section {
                Map(initialPosition: .region(.init(center: moment.location.coordinate,
                                                   latitudinalMeters: 600, longitudinalMeters: 600))) {
                    Marker(moment.title, coordinate: moment.location.coordinate)
                }
                .frame(height: width == .regular ? 280 : 180)
                .listRowInsets(EdgeInsets())
                LabeledContent("Place") { Button(moment.title) { isRenaming = true }.accessibilityHint("Renames the place") }
                LabeledContent("When", value: moment.date.formatted(date: .abbreviated, time: .shortened))
                if let altitude = moment.altitudeLine { Text(altitude) }
            }
            Section {
                if let weather = moment.weatherLine {
                    Label(weather, systemImage: moment.conditionSymbol ?? "cloud")
                } else {
                    Text(moment.weatherProblem ?? "Looking up the weather…").foregroundStyle(.secondary)
                    Button("Try Again") {
                        Task {
                            isRetrying = true
                            await CaptureService.fillDetails(of: moment)
                            isRetrying = false
                        }
                    }
                    .disabled(isRetrying)
                }
            } header: { Text("Weather") } footer: {
                Link("\u{F8FF} Weather and other data sources", destination: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
                    .font(.footnote)
            }
            Section("Photos") {
                let pictures = moment.pictures
                if pictures.count == 1 {
                    PictureTile(picture: pictures[0], maxPixels: 1600) { viewing = pictures[0] }.listRowInsets(EdgeInsets())
                } else if !pictures.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 6)], spacing: 6) {
                        ForEach(pictures) { picture in
                            PictureTile(picture: picture, maxPixels: 500, square: true) { viewing = picture }
                        }
                    }
                }
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Take Photo", systemImage: "camera") { showCamera = true }
                }
                #else
                VisionCameraButton(moment: moment)
                #endif
                PhotosPicker(selection: $pickedPhotos, matching: .images) { Label("Choose Photos", systemImage: "photo.on.rectangle") }
            }
            Section("Notes") {
                TextField("Add notes anytime", text: $moment.note, axis: .vertical).lineLimit(4...)
                VoiceNoteControl(moment: moment)
            }
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(moment.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Share", systemImage: "square.and.arrow.up") { showShare = true }
            Menu("More", systemImage: "ellipsis") {
                Button("Rename Place", systemImage: "pencil") { isRenaming = true }
                if moment.journaledAt != nil {
                    Button("Clear Journal Mark", systemImage: "book.closed") { moment.journaledAt = nil }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { journal.tapped(JournalEntry(moment)) } label: {
                VStack(spacing: 2) {
                    Label("Add to Journal", systemImage: "square.and.pencil").font(.headline)
                    if let sent = moment.journaledAt {
                        Text("Sent \(sent.formatted(date: .abbreviated, time: .shortened))").font(.caption)
                    }
                }
                .frame(maxWidth: 420, minHeight: 36)
            }
            .prominentButton()
            .padding()
        }
        .journalConfirmation(journal)
        .sheet(isPresented: $isRenaming) { RenamePlaceView(moment: moment) }
        .fullScreenCover(item: $viewing) { PhotoViewer(moment: moment, shown: $0.id) }
        .sheet(isPresented: $showShare) { ShareSheet(items: shareItems) { JournalEntry(moment).markSent() } }
        #if os(iOS)
        .fullScreenCover(isPresented: $showCamera) { CameraView { save($0) }.ignoresSafeArea() }
        #endif
        .onChange(of: pickedPhotos) { _, items in
            guard !items.isEmpty else { return }
            pickedPhotos = []
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { save(image) }
                }
            }
        }
        .onDisappear { try? context.save() }
    }

    private func save(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.85) else { return }
        moment.addPhoto(data)
        try? context.save()
    }

    private var shareItems: [Any] {
        let entry = JournalEntry(moment)
        // Journal keeps photos or a place, never both, and drops the photos if it gets the two.
        let images = entry.photos.compactMap(UIImage.init)
        if !images.isEmpty { return [entry.shareText] + images }
        let mapItem = MKMapItem(location: moment.location, address: nil)
        mapItem.name = moment.title
        return [entry.shareText, mapItem]
    }
}

private struct PictureTile: View {
    let picture: Picture
    let maxPixels: Int
    var square = false
    let action: () -> Void

    var body: some View {
        if let image = picture.image(maxPixels: maxPixels) {
            Button(action: action) {
                if square {
                    // Clipping hides the overflow but still takes taps, so the shape is set too.
                    Color.clear.aspectRatio(1, contentMode: .fit)
                        .overlay { image.resizable().scaledToFill().allowsHitTesting(false) }
                        .clipShape(.rect(cornerRadius: 8))
                        .contentShape(.rect)
                } else { image.resizable().scaledToFit() }
            }
            .buttonStyle(.plain).accessibilityLabel("Photo")
        }
    }
}

/// Full-screen photos: swipe between them, or delete the one shown.
private struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let moment: Moment
    @State var shown: String
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            TabView(selection: $shown) {
                ForEach(moment.pictures) { picture in
                    picture.image(maxPixels: 2400)?.resizable().scaledToFit().tag(picture.id)
                }
            }
            .tabViewStyle(.page)
            .background(.black)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) { Button("Delete", systemImage: "trash") { confirmDelete = true } }
            }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .confirmationDialog("Delete This Photo?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Photo", role: .destructive, action: deleteShown)
            }
        }
    }

    private func deleteShown() {
        let before = moment.pictures.firstIndex { $0.id == shown } ?? 0
        moment.removePicture(shown)
        try? Store.container.mainContext.save()
        let left = moment.pictures
        if left.isEmpty { dismiss() } else { shown = left[min(before, left.count - 1)].id }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let onJournal: () -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { activity, completed, _, _ in
            if completed, activity?.rawValue == "com.apple.journal.JournalShareExtension" { onJournal() }
        }
        return sheet
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

#if os(iOS)
struct CameraView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPhoto: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ parent: CameraView) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onPhoto(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
#endif
