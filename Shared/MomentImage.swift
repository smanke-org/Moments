import ImageIO
import SwiftUI

/// One of a moment's photos. The data is only read when asked for.
struct Picture: Identifiable {
    let id: String
    let load: () -> Data?

    private static let cache = NSCache<NSString, CGImage>()

    /// Scaled down to what's shown, so lists don't decode full-size pictures.
    func image(maxPixels: Int) -> Image? {
        let key = "\(id)-\(maxPixels)" as NSString
        if let cached = Self.cache.object(forKey: key) { return Image(decorative: cached, scale: 1) }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: maxPixels] as [CFString: Any] as CFDictionary
        guard let data = load(), let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        Self.cache.setObject(image, forKey: key)
        return Image(decorative: image, scale: 1)
    }
}

extension Moment {
    private var laterPhotos: [MomentPhoto] {
        (morePhotos ?? []).filter { !$0.isDeleted }.sorted { ($0.added, $0.id.uuidString) < ($1.added, $1.id.uuidString) }
    }

    private var coverID: String { "\(id)-\(photoStamp ?? "first")" }

    var pictures: [Picture] {
        (photo == nil ? [] : [Picture(id: coverID) { [weak self] in self?.photo }])
            + laterPhotos.map { photo in Picture(id: photo.id.uuidString) { [weak photo] in photo?.data } }
    }

    var cover: Picture? { pictures.first }

    func addPhoto(_ data: Data) {
        guard photo != nil else { return setPhoto(data) }
        let extra = MomentPhoto(data: data)
        modelContext?.insert(extra)
        extra.moment = self
    }

    func removePicture(_ pictureID: String) {
        if pictureID == coverID {
            // The next photo takes its place.
            let next = laterPhotos.first
            setPhoto(next?.data)
            if let next { remove(next) }
        } else if let extra = laterPhotos.first(where: { $0.id.uuidString == pictureID }) {
            remove(extra)
        }
    }

    private func remove(_ extra: MomentPhoto) {
        morePhotos?.removeAll { $0.id == extra.id }
        modelContext?.delete(extra)
    }
}
