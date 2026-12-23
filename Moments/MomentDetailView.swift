import MapKit
import PhotosUI
import SwiftData
import SwiftUI

let journalShortcutKey = "journalShortcut"
let defaultJournalShortcut = "Create Entry"

struct MomentDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var width
    @AppStorage(journalShortcutKey) private var journalShortcut = defaultJournalShortcut
    @Bindable var moment: Moment
    @State private var pickedPhoto: PhotosPickerItem?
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
            Section("Photo") {
                if let image = moment.image(maxPixels: 1600) {
                    image.resizable().scaledToFit().listRowInsets(EdgeInsets())
                    Button("Remove Photo", role: .destructive) { moment.setPhoto(nil) }
                }
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Take Photo", systemImage: "camera") { showCamera = true }
                }
                PhotosPicker("Choose Photo", selection: $pickedPhoto, matching: .images)
            }
            Section("Notes") {
                TextField("Add notes anytime", text: $moment.note, axis: .vertical).lineLimit(4...)
            }
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(moment.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Share", systemImage: "square.and.arrow.up") { showShare = true } }
        .safeAreaInset(edge: .bottom) {
            Button(action: addToJournal) {
                Label("Add to Journal", systemImage: "square.and.pencil")
                    .font(.headline).frame(maxWidth: 420, minHeight: 36)
            }
            .buttonStyle(.glassProminent)
            .padding()
        }
        .sheet(isPresented: $showShare) { ShareSheet(items: shareItems) }
        .fullScreenCover(isPresented: $showCamera) { CameraView { save($0) }.ignoresSafeArea() }
        .onChange(of: pickedPhoto) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) { save(image) }
                pickedPhoto = nil
            }
        }
        .onDisappear { try? context.save() }
    }

    /// Journal's action is only reachable through Shortcuts, so this runs the user's shortcut,
    /// whose Moments actions return this moment for the next minute.
    private func addToJournal() {
        try? context.save()
        JournalPick.choose(moment)
        var url = URLComponents(string: "shortcuts://run-shortcut")!
        url.queryItems = [URLQueryItem(name: "name", value: journalShortcut)]
        openURL(url.url!)
    }

    private func save(_ image: UIImage) {
        moment.setPhoto(image.jpegData(compressionQuality: 0.85))
        try? context.save()
    }

    private var shareItems: [Any] {
        let mapItem = MKMapItem(location: moment.location, address: nil)
        mapItem.name = moment.title
        // Journal keeps a photo or a place, never both, and drops the photo if it gets the two.
        if let data = moment.photo, let image = UIImage(data: data) { return [moment.shareText, image] }
        return [moment.shareText, mapItem]
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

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
