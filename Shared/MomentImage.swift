import ImageIO
import SwiftUI

extension Moment {
    private static let cache = NSCache<NSString, CGImage>()

    /// Journal's share sheet dates entries today, so an older moment says when it happened.
    var shareText: String {
        let when = Calendar.current.isDateInToday(date) ? "" : date.formatted(date: .long, time: .shortened)
        return [title, when, journalText].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// The photo scaled down to what's shown, so lists don't decode full-size pictures.
    func image(maxPixels: Int) -> Image? {
        guard let photo else { return nil }
        let key = "\(id)-\(photo.count)-\(maxPixels)" as NSString
        if let cached = Self.cache.object(forKey: key) { return Image(decorative: cached, scale: 1) }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: maxPixels] as [CFString: Any] as CFDictionary
        guard let source = CGImageSourceCreateWithData(photo as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        Self.cache.setObject(image, forKey: key)
        return Image(decorative: image, scale: 1)
    }
}
