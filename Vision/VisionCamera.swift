import Photos
import SwiftUI

/// visionOS keeps its cameras to itself, but the top button works in any app. While this
/// waits, a photo taken that way goes straight into the moment.
@MainActor @Observable
final class VisionCamera: NSObject, PHPhotoLibraryChangeObserver {
    private(set) var isWaiting = false
    var problem: String?

    @ObservationIgnored private var since = Date.distantFuture
    @ObservationIgnored private var used: Set<String> = []
    @ObservationIgnored private var onPhoto: ((Data) -> Void)?

    func start(onPhoto: @escaping (Data) -> Void) {
        Task {
            // Limited access never includes a photo that hasn't been taken yet.
            guard await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized else {
                problem = "To add photos you take with the top button, allow Moments full access to Photos in Settings."
                return
            }
            self.onPhoto = onPhoto
            since = .now
            isWaiting = true
            PHPhotoLibrary.shared().register(self)
        }
    }

    func stop() {
        guard isWaiting else { return }
        isWaiting = false
        onPhoto = nil
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    nonisolated func photoLibraryDidChange(_ change: PHChange) { Task { @MainActor in self.look() } }

    private func look() {
        guard isWaiting else { return }
        let options = PHFetchOptions()
        // The date taken, so photos arriving from another device don't count.
        options.predicate = NSPredicate(format: "creationDate > %@", since as NSDate)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        PHAsset.fetchAssets(with: .image, options: options).enumerateObjects { asset, _, _ in
            guard self.used.insert(asset.localIdentifier).inserted else { return }
            let request = PHImageRequestOptions()
            request.deliveryMode = .highQualityFormat
            request.isNetworkAccessAllowed = true
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: request) { data, _, _, _ in
                Task { @MainActor in
                    // A spatial photo holds two views; a JPEG keeps the main one, which Journal can show.
                    guard self.isWaiting, let data, let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.85) else { return }
                    self.onPhoto?(jpeg)
                }
            }
        }
    }
}

struct VisionCameraButton: View {
    let moment: Moment
    @State private var camera = VisionCamera()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(camera.isWaiting ? "Done Taking Photos" : "Take Photo", systemImage: "camera") {
                if camera.isWaiting { camera.stop() } else {
                    camera.start { moment.addPhoto($0); try? Store.container.mainContext.save() }
                }
            }
            if camera.isWaiting {
                Text("Press the top button on your Vision Pro to take a photo. It's added here by itself.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .onDisappear { camera.stop() }
        .alert("Can't See New Photos", isPresented: Binding(get: { camera.problem != nil }, set: { if !$0 { camera.problem = nil } })) {
            Button("OK") {}
        } message: { Text(camera.problem ?? "") }
    }
}
